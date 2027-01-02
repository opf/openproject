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
  class ImportAttributes
    PROJECT_ATTRIBUTES = {
      "name" => :name,
      "description" => :description,
      "status" => :status_code,
      "statusDescription" => :status_explanation,
      "progressPercent" => :progress_percent
    }.freeze
    WORK_PACKAGE_ATTRIBUTES = {
      "title" => :subject,
      "summary" => :description,
      "startDate" => :start_date,
      "dueDate" => :due_date
    }.freeze

    def initialize(transfer:)
      @transfer = transfer
    end

    def project_attributes(data, project, report_type)
      fields = project.available_custom_fields_for_variant(project.type_variant(report_type).id)
      mapped = standard_attributes(data, PROJECT_ATTRIBUTES)
      mapped.merge(custom_attributes(data, fields, project))
    end

    def work_package_attributes(data, project, type, import_status: true)
      work_package = WorkPackage.new(project:, type:)
      mapped = standard_attributes(data, WORK_PACKAGE_ATTRIBUTES)
      mapped[:type_id] = type.id
      mapped[:status_id] = match_reference(Status.all, data["workflowStatus"], "status").id if import_status
      mapped.merge(custom_attributes(data, work_package.available_custom_fields, project))
    end

    def work_package_type(data, project)
      match_reference(project.enabled_types, data["type"], "type")
    end

    private

    def match_reference(collection, reference, fallback_name)
      @transfer.invalid!("invalid_payload") unless reference.is_a?(Hash)

      name = reference["name"]
      system_key = reference["systemKey"]
      @transfer.invalid!("invalid_payload") unless name.is_a?(String) && (system_key.nil? || system_key.is_a?(String))

      criteria = system_key.present? ? { system_key: } : { name: }
      unique_match(collection.where(criteria), name.presence || fallback_name)
    end

    def standard_attributes(data, mapping)
      mapping.each_with_object({}) do |(source, target), attributes|
        attributes[target] = data[source] if data.key?(source)
      end
    end

    def custom_attributes(data, fields, project)
      entries = data.fetch("attributes", [])
      @transfer.invalid!("invalid_payload") unless entries.is_a?(Array)

      entries.each_with_object({}) do |entry, attributes|
        field = custom_field(fields, entry)
        attribute = field.attribute_name.to_sym
        @transfer.invalid!("ambiguous_reference", name: entry["name"]) if attributes.key?(attribute)

        attributes[attribute] = custom_value(entry["value"], field, project)
      end
    end

    def custom_field(fields, entry)
      unless entry.is_a?(Hash) && entry["name"].is_a?(String) && entry.key?("value")
        @transfer.invalid!("invalid_payload")
      end

      criteria = { field_format: entry["fieldType"] }
      if entry["semanticKey"].present?
        criteria[:semantic_key] = entry["semanticKey"]
      else
        criteria[:name] = entry["name"]
      end

      unique_match(fields.where(criteria), entry["name"])
    end

    def custom_value(value, field, project)
      case value
      when Array
        value.map { |member| custom_value(member, field, project) }
      when Hash
        reference_value(value, field, project)
      else
        field.list? && value.present? ? unique_match(field.custom_options.where(value:), value).id : value
      end
    end

    def reference_value(reference, field, project)
      name = reference["name"]
      collection = case reference["kind"]
                   when "person", "group" then principal_scope(reference, project)
                   when "version" then project.shared_versions.where(name:)
                   when "hierarchyItem"
                     CustomField::Hierarchy::Item.where(custom_field: field, label: name, project: [nil, project])
                   else
                     @transfer.invalid!("invalid_reference", name: field.name)
                   end

      unique_match(collection, name || field.name).id
    end

    def principal_scope(reference, project)
      ids = project.principals.select(:id)
      if reference["kind"] == "person"
        User.active.where(id: ids, login: reference["login"].presence)
      else
        Group.where(id: ids, lastname: reference["name"])
      end
    end

    def unique_match(collection, name)
      candidates = collection.limit(2).to_a
      @transfer.invalid!("missing_reference", name:) if candidates.empty?
      @transfer.invalid!("ambiguous_reference", name:) if candidates.many?
      candidates.first
    end
  end
end
