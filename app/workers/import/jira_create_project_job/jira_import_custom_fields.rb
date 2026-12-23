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

module Import
  class JiraCreateProjectJob
    module JiraImportCustomFields
      JIRA_IMPORT_GROUP_KEY = "Jira import"
      SYSTEM_FIELD_CUSTOM_FIELDS = {
        "resolutiondate" => { name: "Resolution Date", field_format: "datetime" },
        "environment" => { name: "Environment", field_format: "text" },
        "votes" => { name: "Votes migrated from Jira", field_format: "int" }
      }.freeze

      def create_system_field_custom_fields
        import_issues = Import::JiraIssue.where(jira_import_id: @jira_import.id)

        SYSTEM_FIELD_CUSTOM_FIELDS.each do |field, options|
          next if exclude_system_field?(field)
          next unless system_field_used?(import_issues, field)

          OpenProject::Mutex.with_advisory_lock(@jira_import, lock_key) do
            find_or_create_system_field_custom_field(field, **options)
          end
        end
      end

      def exclude_system_field?(field)
        field == "resolutiondate" && @jira_import.exclude_resolution_fields?
      end

      def system_field_used?(issues, field)
        (field == "votes" ? issues.with_votes : issues.with_field_set(field)).exists?
      end

      def system_field_value(jira_issue, field)
        if field == "votes"
          jira_issue.payload.dig("fields", "votes", "votes")&.nonzero?
        else
          jira_issue.payload.dig("fields", field)
        end
      end

      def system_field_custom_field(field_key)
        id = @jira_import.system_field_custom_fields[field_key]
        WorkPackageCustomField.find(id) if id
      end

      def collect_custom_field_attributes(custom_field_registry, jira_issue, markup_converter:)
        entries_for_issue(custom_field_registry, jira_issue).to_h do |entry|
          raw_value = jira_issue.payload["fields"][entry[:jira_field].origin_id]
          custom_field = entry[:custom_field]

          [custom_field.attribute_getter, entry[:builder].convert_value(raw_value, custom_field, markup_converter:)]
        end
      end

      def custom_fields_for_issue(custom_field_registry, jira_issue)
        entries_for_issue(custom_field_registry, jira_issue).pluck(:custom_field).uniq
      end

      def entries_for_issue(custom_field_registry, jira_issue)
        issuetype_id = jira_issue.payload.dig("fields", "issuetype", "id")

        custom_field_registry.select do |entry|
          jira_issue.payload["fields"][entry[:jira_field].origin_id].present? && entry[:option_set].for_issuetype?(issuetype_id)
        end
      end

      def custom_fields_for_project(custom_field_registry, jira_project)
        custom_field_registry
          .select { |entry| entry[:option_set].allowed_values_by_project.key?(jira_project.id) }
          .pluck(:custom_field)
          .uniq
      end

      # The values each list custom field has to offer in the project, as
      # { custom_field => [value_id, ...] }. Several Jira fields can share one custom field, so their values add up.
      def project_specific_value_ids(custom_field_registry, jira_project)
        custom_field_registry.each_with_object({}) do |entry, value_ids|
          custom_field = entry[:custom_field]
          allowed_values = entry[:option_set].allowed_values_by_project[jira_project.id]
          next if allowed_values.nil? || custom_field.project_specific_value_restriction.nil?

          value_ids[custom_field] = value_ids.fetch(custom_field, []) |
                                    entry[:builder].value_ids(custom_field, allowed_values)
        end
      end

      def build_custom_field_registry
        jira_field_ids = collect_used_jira_field_ids
        return [] if jira_field_ids.empty?

        Import::JiraField
          .where(jira_import_id: @jira_import.id, origin_id: jira_field_ids)
          .flat_map { |jira_field| build_registry_entries(jira_field) }
      end

      def collect_used_jira_field_ids
        issue_field_values_index[:used_keys].to_a
      end

      # A Jira field becomes one custom field, or several if its options differ by issue type (see OptionSets).
      def build_registry_entries(jira_field)
        return [] if Import::JiraAgileFields::StoryPoints.field?(jira_field)
        return [] unless JiraImportCustomFieldBuilder.supported?(jira_field)

        option_sets(jira_field).map { |option_set| build_registry_entry(jira_field, option_set) }
      end

      def build_registry_entry(jira_field, option_set)
        builder = JiraImportCustomFieldBuilder.new(
          jira_field,
          allowed_values: option_set.allowed_values,
          issuetype_name: issuetype_names[option_set.exception_issuetype_id],
          jira_import: @jira_import
        )

        { jira_field:, option_set:, builder:, custom_field: custom_field_for(jira_field, option_set, builder) }
      end

      def option_sets(jira_field)
        JiraCustomField::OptionSets.new(
          context_groups: string_array_field?(jira_field) ? [string_array_group(jira_field)] : context_groups(jira_field),
          used_options: option_field?(jira_field) ? issue_option_values(jira_field) : [],
          scopes: issue_scopes(jira_field)
        ).to_a
      end

      def issuetype_names
        @issuetype_names ||= Import::JiraIssueType.where(jira_import_id: @jira_import.id)
                                                  .to_h { |issue_type| [issue_type.origin_id, issue_type.payload["name"]] }
      end

      def string_array_field?(jira_field)
        schema = jira_field.payload["schema"] || {}
        schema["type"] == "array" && schema["items"] == "string"
      end

      def option_field?(jira_field)
        schema = jira_field.payload["schema"] || {}
        %w[option option-with-child].include?(schema["type"]) ||
          (schema["type"] == "array" && schema["items"] == "option")
      end

      def string_array_group(jira_field)
        allowed_values = context_groups(jira_field).flat_map { |group| group["allowedValues"] }
        allowed_values += issue_string_values(jira_field).map { { "value" => it } }

        { "projects" => [], "issuetypes" => [], "allowedValues" => allowed_values }
      end

      def context_groups(jira_field)
        Array(jira_field.payload["contextGroups"]).map do |group|
          group.merge("allowedValues" => Array(group["allowedValues"]))
        end
      end

      def issue_option_values(jira_field)
        issue_field_values_index[:options].fetch(jira_field.origin_id, [])
      end

      def issue_string_values(jira_field)
        issue_field_values_index[:strings].fetch(jira_field.origin_id, [])
      end

      def issue_scopes(jira_field)
        issue_field_values_index[:scopes].fetch(jira_field.origin_id, [])
      end

      def issue_field_values_index
        @issue_field_values_index ||= Import::JiraCustomField::IssueValueIndex.load(@jira_import) ||
                                      Import::JiraCustomField::IssueValueIndex.scan(@jira_import)
      end

      def custom_field_for(jira_field, option_set, builder)
        key = [JiraCustomField::ContextSignature.key(option_set.allowed_values), *option_set.issuetype_ids].join(":")
        custom_field = mapped_custom_field(jira_field, key) || locked_find_or_create_custom_field(jira_field, builder)
        custom_field_mapping[jira_field.origin_id][key] = custom_field.id
        custom_field
      end

      def mapped_custom_field(jira_field, key)
        id = stored_custom_field_mapping(jira_field)[key]
        return if id.blank?

        custom_field = WorkPackageCustomField.find_by(id:)
        run_custom_field_ids << custom_field.id if custom_field
        custom_field
      end

      # Custom fields are created once per run by JiraCreateCustomFieldsJob, which records the
      # mapping the per-project jobs read instead of creating anything themselves. A per-project
      # job only gets here when that mapping is missing, eg. Jira < 9.3, and those jobs run concurrently,
      # so creation still has to be serialized.
      def locked_find_or_create_custom_field(jira_field, builder)
        jira_import = jira_field.jira_import
        OpenProject::Mutex.with_advisory_lock(jira_import, lock_key) do
          find_or_create_custom_field(jira_field, builder)
        end
      end

      def stored_custom_field_mapping(jira_field)
        (jira_field.issue_values || {})["custom_fields"] || {}
      end

      def custom_field_mapping
        @custom_field_mapping ||= Hash.new { |hash, origin_id| hash[origin_id] = {} }
      end

      def store_custom_field_mapping
        return if custom_field_mapping.empty?

        jira_fields = Import::JiraField
                        .where(jira_import_id: @jira_import.id, origin_id: custom_field_mapping.keys)
                        .index_by(&:origin_id)
        Import::JiraField.transaction do
          custom_field_mapping.each do |origin_id, mapping|
            jira_field = jira_fields[origin_id]
            jira_field&.update!(issue_values: (jira_field.issue_values || {}).merge("custom_fields" => mapping))
          end
        end
      end

      def run_custom_field_ids
        @run_custom_field_ids ||= Set.new
      end

      def find_or_create_custom_field(jira_field, builder)
        existing_cf = builder.find_existing_custom_field(run_custom_field_ids:)
        custom_field = if existing_cf
                         reuse_custom_field(existing_cf, jira_field)
                       else
                         create_custom_field(jira_field, builder)
                       end
        run_custom_field_ids << custom_field.id
        custom_field
      end

      def reuse_custom_field(custom_field, jira_field)
        with_log_context(jira_object_type: "customField", jira_object_id_or_name: custom_field.name) do
          Rails.logger.debug "Reusing custom field"
          enable_project_specific_values(custom_field)
        end
        create_reference!(op_leg: custom_field, jira_leg: jira_field, jira_import: @jira_import, uses_existing: true)
        custom_field
      end

      # The block filter keeps all values available in the projects that already use the custom field.
      def enable_project_specific_values(custom_field)
        return unless custom_field.project_specific_values_supported?
        return if custom_field.project_specific_value_restriction.present?

        service_call = CustomFields::UpdateService
                         .new(user: User.system, model: custom_field, contract_class: EmptyContract)
                         .call(project_specific_value_restriction: "block")
        raise service_call.message if service_call.failure?
      end

      def create_custom_field(jira_field, builder)
        name, field_format = builder.custom_field_settings
        custom_field = create_work_package_custom_field(
          name:,
          field_format:,
          error_name: jira_field.payload["name"],
          **builder.custom_field_parameters
        )
        create_reference!(op_leg: custom_field, jira_leg: jira_field, jira_import: @jira_import, uses_existing: false)
        builder.custom_field_post_processing(custom_field)
        custom_field
      end

      def create_work_package_custom_field(error_name:, **params)
        with_log_context(jira_object_type: "customField", jira_object_id_or_name: params[:name]) do
          Rails.logger.debug "Creating custom field"
          # EmptyContract is used to import the same data on every plan
          service_call = CustomFields::CreateService
            .new(user: @system_user, contract_class: EmptyContract)
            .call(type: "WorkPackageCustomField", is_required: false, is_for_all: false, **params)
          return service_call.result if service_call.success?

          raise I18n.t("admin.jira.errors.custom_field_creation_failed", name: error_name, message: service_call.message)
        end
      end

      def find_or_create_system_field_custom_field(field, name:, field_format:)
        compatible = CustomFieldNames.candidates(name).select { it.field_format == field_format }
        existing_cf = CustomFieldNames.best_match(compatible, name)
        custom_field = existing_cf ? reuse_custom_field(existing_cf, nil) : create_system_field_custom_field(name:, field_format:)
        @jira_import.update!(
          system_field_custom_fields: @jira_import.system_field_custom_fields.merge(field => custom_field.id)
        )
      end

      def create_system_field_custom_field(name:, field_format:)
        custom_field = create_work_package_custom_field(
          name: CustomFieldNames.unique_name(name),
          field_format:,
          error_name: name
        )
        create_reference!(op_leg: custom_field, jira_leg: nil, jira_import: @jira_import, uses_existing: false)
        custom_field
      end

      def lock_key
        "jira_import_#{@jira_import.id}_find_or_create_custom_field"
      end
    end
  end
end
