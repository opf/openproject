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
  class ProvisionProjectService
    def initialize(user:)
      @user = user
    end

    def call(payload:)
      return failure(:invalid_payload) unless valid_document?(payload)

      @data = project_data(payload)
      @errors = Project.new.errors
      @parent = find_parent

      return unauthorized unless can_access_project?

      provision_transaction
    rescue ActiveRecord::RecordInvalid => e
      ServiceResult.failure(errors: e.record.errors)
    rescue ActiveRecord::RecordNotUnique
      conflict(:project_conflict, name: data.fetch("identifier"))
    end

    private

    attr_reader :user, :data, :errors, :parent

    def provision_transaction
      result = nil
      Project.transaction(requires_new: true) do
        lock_name = "status_reporting_project_#{data.fetch('identifier').downcase}"
        result = OpenProject::Mutex.with_advisory_lock(Project, lock_name, transaction: true) { provision }
        raise ActiveRecord::Rollback if result.failure?
      end
      result
    end

    def project_data(payload)
      payload.deep_stringify_keys.fetch("project").tap do |project|
        project.fetch("types").each { |definition| definition.reverse_merge!("reporterField" => nil) }
      end
    end

    def valid_document?(payload)
      return false unless payload.is_a?(Hash)

      document = payload.deep_stringify_keys
      project = document["project"]
      document["format"] == ProjectConfiguration::FORMAT &&
        document["formatVersion"] == ProjectConfiguration::VERSION &&
        project.is_a?(Hash) && valid_project_data?(project)
    end

    def valid_project_data?(project)
      valid_project_attributes?(project) &&
        list?(project["enabledModules"]) { |name| nonempty_string?(name) } &&
        list?(project["fields"]) { |field| field_reference?(field) } &&
        list?(project["types"]) { |variant| variant_definition?(variant) }
    end

    def valid_project_attributes?(project)
      %w[id identifier name].all? { |key| nonempty_string?(project[key]) } &&
        optional_strings?(project, %w[parentIdentifier description status statusDescription]) &&
        (project["progressPercent"].nil? || project["progressPercent"].is_a?(Integer))
    end

    def variant_definition?(variant)
      variant.is_a?(Hash) && valid_variant_attributes?(variant) &&
        valid_variant_fields?(variant) && valid_variant_form?(variant)
    end

    def valid_variant_attributes?(variant)
      %w[type workflow form].all? { |key| nonempty_string?(variant[key]) } &&
        optional_strings?(variant, %w[name description systemKey]) &&
        %w[projectOwned statusReportEnabled].all? { |key| boolean?(variant[key]) } &&
        list?(variant["statuses"]) { |name| nonempty_string?(name) }
    end

    def valid_variant_fields?(variant)
      %w[formFields projectFields].all? { |key| list?(variant[key]) { |field| field_reference?(field) } } &&
        %w[revisionField reporterField].all? { |key| variant[key].nil? || field_reference?(variant[key]) }
    end

    def valid_variant_form?(variant)
      list?(variant["tables"]) { |table| table.is_a?(Hash) } &&
        %w[excludedElements requiredAttributes].all? { |key| list?(variant[key]) { |element| element_reference?(element) } }
    end

    def field_reference?(field)
      field.is_a?(Hash) && nonempty_string?(field["name"]) && nonempty_string?(field["fieldType"]) &&
        optional_strings?(field, %w[semanticKey])
    end

    def element_reference?(element)
      return false unless element.is_a?(Hash) && element.one?

      nonempty_string?(element["attribute"]) || nonempty_string?(element["table"]) || field_reference?(element["field"])
    end

    def boolean?(value) = value.equal?(true) || value.equal?(false)
    def optional_strings?(object, keys) = keys.all? { |key| object[key].nil? || object[key].is_a?(String) }
    def nonempty_string?(value) = value.is_a?(String) && value.present?
    def list?(value, &) = value.is_a?(Array) && value.all?(&)

    def can_access_project?
      existing = existing_project
      return user.allowed_in_project?(:edit_project, existing) if existing

      user.allowed_globally?(:add_project) || (parent && user.allowed_in_project?(:add_subprojects, parent))
    end

    def provision
      existing = existing_project
      return handle_existing(existing) if existing

      validate_modules
      fields = resolve_project_fields(data.fetch("fields"))
      variants = resolve_variants
      return ServiceResult.failure(errors:) if errors.any?

      create_project.bind { |project| configure_project(project, fields, variants) }
    end

    def resolve_variants
      definitions = data.fetch("types")
      variants = definitions.filter_map { |definition| resolve_variant(definition) }
      type_ids = variants.map { |variant| (variant[:type] || variant.fetch(:variant).type).id }
      error(:duplicate_types) if type_ids.uniq.size != type_ids.size
      variants
    end

    def existing_project
      Project.where("LOWER(identifier) = LOWER(?)", data.fetch("identifier")).first
    end

    def handle_existing(project)
      return unauthorized unless user.allowed_in_project?(:edit_project, project)

      configuration = ProjectConfiguration.new(project, current_user: user).configuration.deep_stringify_keys
      if project.project? && configurations_match?(configuration)
        ServiceResult.success(result: project)
      else
        conflict(:project_conflict, name: data.fetch("identifier"))
      end
    end

    def configurations_match?(configuration)
      expected = data.slice(*configuration.keys)
      configuration.except("types") == expected.except("types") &&
        comparable_variants(configuration.fetch("types")) == comparable_variants(expected.fetch("types"))
    end

    def comparable_variants(variants)
      variants.map { |definition| comparable_variant(definition) }.sort_by { |definition| definition.fetch("type") }
    end

    def comparable_variant(definition)
      key = definition["systemKey"]
      return definition unless key == Type::STATUS_REPORT_KEY

      VariantConfiguration.without_legacy_report_fields(definition)
                          .except("workflow", "statuses")
                          .merge("type" => key)
    end

    def find_parent
      identifier = data["parentIdentifier"]
      return if identifier.blank?

      match = Project.visible(user).where("LOWER(identifier) = LOWER(?)", identifier).first
      error(:missing_parent, name: identifier) unless match
      match
    end

    def validate_modules
      available = OpenProject::AccessControl.available_project_modules.map(&:to_s)
      (data.fetch("enabledModules") - available).each { |name| error(:missing_module, name:) }
    end

    def resolve_project_fields(references)
      scope = user.admin? ? ProjectCustomField.all : ProjectCustomField.where(admin_only: false)
      references.filter_map { |reference| resolve_field(scope, reference) }.uniq
    end

    def resolve_field(scope, reference)
      name, format, key = reference.values_at("name", "fieldType", "semanticKey")
      candidates = scope.where(field_format: format)
      candidates = key.present? ? candidates.where(semantic_key: key) : candidates.where("LOWER(name) = LOWER(?)", name)
      unique_reference(candidates, :field, name)
    end

    def resolve_variant(definition)
      type = resolve_type(definition)
      return resolve_report_variant(type, definition) if type&.status_report?

      workflow = named_reference(::Workflow.all, :workflow, definition.fetch("workflow"))
      form = named_reference(FormConfiguration.all, :form, definition.fetch("form"))
      validate_workflow(workflow, type, definition.fetch("statuses"))
      return unless type && workflow && form

      if definition.fetch("projectOwned")
        resolve_project_variant(type, workflow, form, definition)
      else
        resolve_global_variant(type, definition)
      end
    end

    def resolve_report_variant(type, definition)
      definition = VariantConfiguration.without_legacy_report_fields(definition).merge("systemKey" => type.system_key)
      return resolve_global_variant(type, definition) unless definition.fetch("projectOwned")

      form = named_reference(FormConfiguration.all, :form, definition.fetch("form"))
      resolve_project_variant(type, type.default_variant.workflow, form, definition) if form
    end

    def resolve_type(definition)
      name = definition.fetch("type")
      if (key = definition["systemKey"]).present?
        unique_reference(Type.where(system_key: key), :type, name)
      else
        named_reference(Type.all, :type, name)
      end
    end

    def validate_workflow(workflow, type, names)
      return unless workflow

      available = VariantConfiguration.workflow_statuses(workflow, type:)
      (names - available).each { |name| error(:missing_status, name:, workflow: workflow.name) }
      error(:different_workflow, name: workflow.name) if (available - names).present?
    end

    def resolve_global_variant(type, definition)
      name = definition["name"]
      variant = if name.present?
                  named_reference(type.variants.global, :variant, name, name_column: :variant_name)
                else
                  unique_reference(type.variants.default_variant, :variant, type.name)
                end
      return unless variant

      error(:different_variant, name: variant.composite_name) unless global_variant_matches?(variant, definition)
      { variant: }
    end

    def global_variant_matches?(variant, definition)
      configuration = VariantConfiguration.new(variant, current_user: user).export.deep_stringify_keys
      return configuration.except("systemKey") == definition unless definition.key?("systemKey")

      comparable_variant(configuration) == comparable_variant(definition)
    end

    def resolve_project_variant(type, workflow, form, definition)
      unless type.allow_project_variants?
        error(:project_variants_disabled, name: type.name)
        return
      end

      configuration = VariantConfiguration.new(TypeVariant.new(type:, form_configuration: form, workflow:), current_user: user)
      validate_form(configuration, form, definition)
      {
        type:,
        workflow:,
        form:,
        definition:,
        excluded: resolve_elements(form, definition.fetch("excludedElements")),
        required: resolve_elements(form, definition.fetch("requiredAttributes")),
        fields: resolve_project_fields(definition.fetch("projectFields")),
        **resolve_report_fields(form, definition)
      }
    end

    def resolve_report_fields(form, definition)
      {
        revision_field: resolve_report_field(form, definition["revisionField"], "int"),
        reporter_field: resolve_report_field(form, definition["reporterField"], "user")
      }
    end

    def validate_form(configuration, form, definition)
      definition.fetch("formFields").each { |reference| resolve_field(form.custom_fields, reference) }
      error(:different_form, name: form.name) if configuration.tables.map(&:deep_stringify_keys) != definition.fetch("tables")
    end

    def resolve_elements(form, references)
      references.filter_map do |reference|
        if (field = reference["field"])
          resolve_field(form.custom_fields, field)&.attribute_name
        elsif (table = reference["table"])
          resolve_table(form, table)
        else
          resolve_attribute(form, reference["attribute"])
        end
      end
    end

    def resolve_report_field(form, reference, field_format)
      return if reference.nil?

      resolve_field(form.custom_fields.where(field_format:, multi_value: false), reference)
    end

    def resolve_attribute(form, attribute)
      return attribute if form.work_package_attributes.key?(attribute)

      error(:missing_attribute, name: attribute)
      nil
    end

    def resolve_table(form, name)
      groups = form.form_groups.kind_query.where(label: name).or(form.form_groups.kind_query.where(default_key: name))
      group = unique_reference(groups, :table, name)
      "query_#{group.query_id}" if group
    end

    def named_reference(scope, kind, name, name_column: :name)
      column = scope.model.arel_table[name_column]
      lower_column = Arel::Nodes::NamedFunction.new("LOWER", [column])
      unique_reference(scope.where(lower_column.eq(name.downcase)), kind, name)
    end

    def unique_reference(scope, kind, name)
      matches = scope.limit(2).to_a
      return matches.first if matches.one?

      kind_name = I18n.t("status_reporting_project_provisioning.kinds.#{kind}")
      error(matches.empty? ? :missing_reference : :ambiguous_reference, kind: kind_name, name:)
      nil
    end

    def create_project
      identifier, name, description, status_code, status_explanation, progress_percent =
        data.values_at("identifier", "name", "description", "status", "statusDescription", "progressPercent")
      ::Projects::CreateService.new(user:).call(
        workspace_type: "project",
        identifier:,
        name:,
        description:,
        status_code:,
        status_explanation:,
        progress_percent:,
        parent:,
        public: false,
        enabled_module_names: Setting.default_projects_modules - ["status_reporting"],
        project_types: [],
        send_notifications: false
      )
    end

    def configure_project(project, fields, variants)
      modules = data.fetch("enabledModules")
      configure_modules(project, modules - ["status_reporting"])
        .bind { configure_project_fields(project, fields) }
        .bind { configure_variants(project, variants) }
        .bind { configure_modules(project, modules) }
        .map { project }
    end

    def configure_modules(project, modules)
      return ServiceResult.success if project.enabled_module_names.sort == modules.sort

      ::Projects::EnabledModulesService.new(user:, model: project).call(enabled_modules: modules)
    end

    def configure_project_fields(project, fields)
      return ServiceResult.success if project.project_custom_field_ids.sort == fields.map(&:id).sort
      return unauthorized unless user.allowed_in_project?(:select_project_custom_fields, project)

      project.project_custom_fields = fields
      ServiceResult.success
    end

    def configure_variants(project, variants)
      variants.reduce(ServiceResult.success) do |result, configuration|
        result.bind do
          resolve_or_create_variant(project, configuration).bind do |variant|
            ::Projects::Types::AddService.new(user:, model: project).call(variant:)
          end
        end
      end
    end

    def resolve_or_create_variant(project, configuration)
      return ServiceResult.success(result: configuration[:variant]) if configuration.key?(:variant)

      definition = configuration.fetch(:definition)
      ::WorkPackageTypes::CreateVariantService.new(user:, type: configuration.fetch(:type))
        .call(variant_name: definition["name"], description: definition["description"], project_id: project.id)
        .map do |variant|
          configure_project_variant(variant, configuration)
        end
    end

    def configure_project_variant(variant, configuration)
      variant.assign_attributes(
        workflow: configuration.fetch(:workflow),
        form_configuration: configuration.fetch(:form),
        form_configuration_excluded_elements: configuration.fetch(:excluded),
        required_attributes: configuration.fetch(:required),
        linked_aspects: [TypeVariant::DEFAULTS]
      )
      configure_variant_export(variant, configuration)
      variant.save!
      variant.project_custom_fields = configuration.fetch(:fields)
      variant
    end

    def configure_variant_export(variant, configuration)
      definition = configuration.fetch(:definition)
      if variant.pdf_export_templates.find("status_report").enabled != definition.fetch("statusReportEnabled")
        variant.pdf_export_templates.toggle("status_report")
      end
      settings = {
        revision_custom_field_id: configuration[:revision_field]&.id,
        reporter_custom_field_id: configuration[:reporter_field]&.id
      }.compact
      variant.pdf_export_templates.update_settings("status_report", settings) if settings.present?
    end

    def unauthorized
      failure(:error_unauthorized)
    end

    def conflict(message, **)
      failure(:error_conflict, message: I18n.t("status_reporting_project_provisioning.#{message}", **))
    end

    def failure(type, **)
      result = ServiceResult.failure(result: Project.new)
      if %i[error_unauthorized error_conflict].include?(type)
        result.errors.add(:base, type, **)
      else
        result.errors.add(:base, I18n.t("status_reporting_project_provisioning.#{type}", **))
      end
      result
    end

    def error(type, **)
      errors.add(:base, I18n.t("status_reporting_project_provisioning.#{type}", **))
    end
  end
end
