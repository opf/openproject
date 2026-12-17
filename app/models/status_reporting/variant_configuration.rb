# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# OpenProject is a fork of ChiliProject, which is a fork of Redmine. The copyright follows:
# Copyright (C) 2006-2013 Jean-Philippe Lang
# Copyright (C) 2010-2013 the ChiliProject Team
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License
# as published by the Free Software Foundation; either version 2
# of the License, or (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module StatusReporting
  class VariantConfiguration
    def self.field_reference(field)
      { name: field.name, fieldType: field.field_format }.tap do |reference|
        reference[:semanticKey] = field.semantic_key if field.semantic_key.present?
      end
    end

    def self.workflow_statuses(workflow, type:)
      return workflow.statuses.pluck(:name).sort unless type&.status_report?

      workflow.statuses.map { |status| Workflow.key_for(status) || status.name }.sort
    end

    def self.without_legacy_report_fields(definition)
      legacy_fields = definition.values_at("reporterField", "revisionField").compact
      return definition if legacy_fields.empty?

      legacy_elements = legacy_fields.map { |field| { "field" => field } }
      definition.merge(
        "reporterField" => nil,
        "revisionField" => nil,
        "formFields" => definition.fetch("formFields") - legacy_fields,
        "excludedElements" => definition.fetch("excludedElements") - legacy_elements,
        "requiredAttributes" => definition.fetch("requiredAttributes") - legacy_elements
      )
    end

    def initialize(variant, current_user:)
      @variant = variant
      @current_user = current_user
    end

    def export
      identity.merge(form_definition, workflow_definition, report_configuration)
    end

    def element(key)
      if (id = CustomField.id_from_attribute_name(key) || CustomField.id_from_column_name(key))
        { field: self.class.field_reference(WorkPackageCustomField.find(id)) }
      elsif (query_id = Type::QueryGroup.query_attribute_id(key))
        { table: table_name(form.form_groups.find_by!(query_id:)) }
      else
        { attribute: key.to_s }
      end
    end

    def tables
      form.form_groups.kind_query.includes(:query).map do |group|
        {
          name: table_name(group),
          columns: group.query.columns.map { |column| element(column.name) },
          filters: table_filters(group.query)
        }
      end
    end

    private

    attr_reader :variant, :current_user

    delegate :form_configuration, :workflow, to: :variant
    alias_method :form, :form_configuration

    def identity
      type = variant.type
      { type: type.name, name: variant.variant_name, projectOwned: variant.project_owned?,
        description: variant.description }.tap do |identity|
        identity[:systemKey] = type.system_key if type.status_report?
      end
    end

    def form_definition
      {
        form: form.name,
        formFields: field_references(form.custom_fields.where.not(id: legacy_report_field_ids)),
        tables:,
        excludedElements: form_elements(variant.excluded_elements(TypeVariant::FORM_CONFIGURATION)),
        requiredAttributes: form_elements(variant.required_attributes)
      }
    end

    def form_elements(keys)
      keys.reject { |key| legacy_report_field_ids.include?(CustomField.id_from_attribute_name(key)) }
          .map { |key| element(key) }
    end

    def workflow_definition
      { workflow: workflow.name, statuses: self.class.workflow_statuses(workflow, type: variant.type) }
    end

    def report_configuration
      {
        projectFields: project_fields,
        statusReportEnabled: variant.pdf_export_templates.find("status_report").enabled,
        revisionField: report_field(:revision_custom_field_id),
        reporterField: report_field(:reporter_custom_field_id)
      }
    end

    def project_fields
      scope = ProjectCustomField.visible(current_user, project: variant.project)
      ids = variant.project_custom_field_type_mappings.pluck(:custom_field_id)
      field_references(scope.where(id: ids))
    end

    def field_references(fields)
      fields.map { |field| self.class.field_reference(field) }.sort_by { |reference| reference.values_at(:name, :fieldType) }
    end

    def report_field(setting)
      return if variant.type.status_report?

      field_id = report_settings[setting]
      field = variant.custom_fields.find_by(id: field_id)
      self.class.field_reference(field) if field
    end

    def report_settings
      @report_settings ||= variant.pdf_export_templates.settings_for("status_report")
    end

    def legacy_report_field_ids
      return [] unless variant.type.status_report?

      @legacy_report_field_ids ||= report_settings.values_at(:reporter_custom_field_id, :revision_custom_field_id)
                                                 .compact_blank.map(&:to_i)
    end

    def table_name(group)
      group.label.presence || group.default_key.to_s
    end

    def table_filters(query)
      references = query.filters.filter_map do |filter|
        case filter.name.to_s
        when "type_id"
          filter_reference(filter, Type)
        when "status_id"
          filter_reference(filter, Status)
        end
      end
      references.sort_by { |reference| reference.values_at(:name, :operator) }
    end

    def filter_reference(filter, model)
      { name: filter.name.to_s, operator: filter.operator,
        values: model.where(id: filter.values).pluck(:name).sort }
    end
  end
end
