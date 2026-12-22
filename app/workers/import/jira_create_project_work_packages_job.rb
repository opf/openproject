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
  class JiraCreateProjectWorkPackagesJob < ProgressableJob
    include Import::JiraOpenProjectReferenceCreation
    include ::Import::JiraCreateProjectJob::JiraImportCustomFields
    include Import::JiraJobUtils
    include Import::JiraJobLogging
    include Import::JiraProjectIssuesJob

    on_shutdown do
      # Update project.wp_sequence_counter to max sequence_number found in migrated from jira work_packages
      # or 0 in case there are no work_packages in the project.
      Project
        .where(id: @project.id)
        .update_all(["wp_sequence_counter = (SELECT COALESCE(MAX(sequence_number), 0) " \
                     "FROM work_packages WHERE project_id = ?)", @project.id])
      Import::ProjectSettings.allow_multiple_active_sprints_if_several_active(@project)
      Import::ProjectSettings.enable_backlogs_for_story_points(@project)
    end

    def text
      jira_project_name = Import::JiraProject.find(arguments[1]).payload["name"]
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title", jira_project_name:)
    end

    # rubocop:disable-next Metrics/AbcSize
    def build_enumerator(jira_import_id, jira_project_id, cursor:)
      jira_project = jira_project(jira_project_id)
      @jira_import = Import::JiraImport.find(jira_import_id)
      jira = @jira_import.jira
      @jira_id = jira.id
      @jira_base_url = jira.url
      @system_user = User.system
      @jira_client = jira.client

      @project_role = Role.find_by!(name: "JiraMember")
      @custom_field_registry = build_custom_field_registry

      @project = JiraOpenProjectReference.find_by!(
        jira_entity_id: jira_project.id,
        jira_entity_class: jira_project.class.to_s
      ).op_leg

      setup_system_field_custom_fields(jira_project)
      @sprint_field = Import::JiraIssueSprintField.from_staged_fields(@jira_import)
      @story_points_field = Import::JiraAgileFields::StoryPoints.from_staged_fields(@jira_import)

      cursor ||= @jira_import.get_job_cursor(self)
      enumerator_builder.active_record_on_records(
        Import::JiraIssue.where(jira_import_id:, jira_project_id:),
        cursor: cursor
      )
    end

    # rubocop:disable-next Metrics/AbcSize
    def each_iteration(jira_issue, _jira_import_id, _jira_project_id)
      jira_issue_key = jira_issue.payload["key"]
      with_log_context(jira_issue_key:) do
        Journal::NotificationConfiguration.with(false) do
          Journal::EventConfiguration.with(false) do
            ActiveRecord::Base.transaction do
              type = find_type(jira_issue)
              type_variant = type_variant(type)
              status = find_status(jira_issue)
              ensure_type_has_custom_fields(type_variant, jira_issue)
              priority = find_priority(jira_issue) || IssuePriority.default || IssuePriority.active.first

              raise "Create a priority. OpenProject work package requires a priority!" if priority.blank?

              attachment_ids, attachment_paths_by_name = prepare_attachments(jira_issue, @project)
              create_work_package(jira_issue:,
                                  project: @project,
                                  type:,
                                  status:,
                                  priority:,
                                  custom_field_registry: @custom_field_registry,
                                  attachment_ids:,
                                  attachment_paths_by_name:)
              # Jira attachments cannot be replaced, so both timestamps take the date the file was attached
              # in Jira rather than the date the import created the attachment. This has to follow the
              # work package's creation, which touched their updated_at when claiming them.
              match_attachment_updated_at_to_created_at(attachment_ids)
              @jira_import.set_job_cursor(self, jira_issue.id)
            end
          end
        end
      end
    end

    private

    def new_custom_fields_in_type(jira_issue, type_variant, custom_field_registry)
      custom_fields = custom_fields_for_issue(custom_field_registry, jira_issue)
      custom_fields.concat(@system_field_cfs.values)

      existing_cf_ids = type_variant.custom_field_ids
      custom_fields.reject { |cf| existing_cf_ids.include?(cf.id) }
    end

    def update_custom_fields_in_type(type_variant, new_custom_fields)
      new_cf_keys = new_custom_fields.map(&:attribute_name)
      groups = type_variant.attribute_groups.map { |g| [g.key, g.is_a?(Type::QueryGroup) ? [g.query_attribute_name] : g.attributes] }

      remove_custom_fields_from_other_groups(groups, new_cf_keys)
      add_or_update_jira_import_group(groups, new_cf_keys)

      type_variant.attribute_groups = groups
      type_variant.save!
      type_variant.reload
    end

    def remove_custom_fields_from_other_groups(groups, cf_keys)
      groups.each do |group|
        next if group[0] == JIRA_IMPORT_GROUP_KEY

        group[1] -= cf_keys
      end
    end

    def add_or_update_jira_import_group(groups, cf_keys)
      jira_group = groups.find { |g| g[0] == JIRA_IMPORT_GROUP_KEY }
      if jira_group
        jira_group[1] |= cf_keys
      else
        groups << [JIRA_IMPORT_GROUP_KEY, cf_keys]
      end
    end

    def find_type(jira_issue)
      find_op_leg_by_name!(Type, jira_issue.payload.dig("fields", "issuetype", "name"))
    end

    def type_variant(type)
      @type_variants ||= {}
      @type_variants[type.id] ||= TypeVariant.owned_by(@project).find_by!(type:)
    end

    def find_status(jira_issue)
      fields = jira_issue.payload["fields"]
      name = @jira_import.status_name(fields.dig("status", "name"), fields.dig("resolution", "name"))
      find_op_leg_by_name!(Status, name)
    end

    def find_priority(jira_issue)
      name = jira_issue.payload.dig("fields", "priority", "name")
      find_op_leg_by_name!(IssuePriority, name) if name
    end

    def find_op_leg_by_name!(klass, name)
      @op_legs_by_name ||= {}
      @op_legs_by_name[[klass, name]] ||= @jira_import.find_op_leg_by_name!(klass, name)
    end

    def ensure_type_has_custom_fields(type_variant, jira_issue)
      new_custom_fields = new_custom_fields_in_type(jira_issue, type_variant, @custom_field_registry)
      update_custom_fields_in_type(type_variant, new_custom_fields) if new_custom_fields.any?
    end

    def setup_system_field_custom_fields(jira_project)
      project_issues = Import::JiraIssue.where(jira_import_id: @jira_import.id, jira_project_id: jira_project.id)
      @system_field_cfs = SYSTEM_FIELD_CUSTOM_FIELDS.keys.filter_map do |field|
        next if exclude_system_field?(field)

        custom_field = system_field_custom_field(field)
        next unless custom_field && system_field_used?(project_issues, field)

        [field, custom_field]
      end.to_h
    end

    def system_field_cf_attrs(jira_issue, attachment_paths_by_name:)
      @system_field_cfs.each_with_object({}) do |(field, custom_field), attrs|
        raw = system_field_value(jira_issue, field)
        next if raw.blank?

        attrs[custom_field.attribute_getter] =
          convert_system_field_value(field, raw, attachment_paths_by_name:)
      end
    end

    def convert_system_field_value(field, raw, attachment_paths_by_name:)
      case SYSTEM_FIELD_CUSTOM_FIELDS.dig(field, :field_format)
      when "datetime" then Time.zone.parse(raw).iso8601
      when "text" then Import::JiraWikiMarkupConverter.new(raw.to_s, attachment_paths_by_name:).convert
      else raw
      end
    end

    def label_attrs(jira_issue)
      issue_labels = jira_label_names(jira_issue).index_with { find_label(it) }
      log_missing_labels(issue_labels)

      label_ids = issue_labels.values.compact.map(&:id)
      label_ids.any? ? { label_ids: } : {}
    end

    def jira_label_names(jira_issue)
      labels = jira_issue.payload.dig("fields", "labels")
      return [] unless labels.is_a?(Array)

      labels.filter_map { it.to_s.squish.presence }
    end

    def log_missing_labels(issue_labels)
      missing = issue_labels.filter_map { |name, label| name if label.nil? }
      return if missing.empty?

      Rails.logger.warn("Skipping jira labels without an OpenProject label: #{missing.join(', ')}")
    end

    def find_label(name) = labels_by_name[name.downcase]

    def labels_by_name
      @labels_by_name ||= Hash.new { |cache, name| cache[name] = Label.named(name).first }
    end

    def external_links(jira_issue)
      remote_links = jira_issue.payload.fetch("remote_links", [])
      with_url, without_url = remote_links.partition { it.dig("object", "url").present? }
      without_url.each { log_remote_link_without_url(it) }

      with_url.map { external_link(it) }
    end

    def external_link(remote_link)
      ExternalLink.new(
        url: remote_link["object"]["url"],
        title: remote_link["object"]["title"],
        description: remote_link["object"]["summary"],
        application_type: remote_link.dig("application", "type")
      )
    end

    def log_remote_link_without_url(remote_link)
      with_log_context(jira_object_type: "remoteLink", jira_object_id_or_name: remote_link["id"]) do
        Rails.logger.warn "Skipping remote link without a URL"
      end
    end

    # rubocop:disable-next Metrics/AbcSize, Metrics/PerceivedComplexity
    def create_work_package(jira_issue:,
                            project:,
                            type:,
                            status:,
                            priority:,
                            custom_field_registry:,
                            attachment_ids:,
                            attachment_paths_by_name:)
      Rails.logger.debug "Creating work package"

      due_date = jira_issue.payload.dig("fields", "duedate")&.to_date
      author, reporter, assigned_to = resolve_users(jira_issue:)
      create_members(project, [author, reporter, assigned_to])
      custom_field_attrs = collect_custom_field_attributes(custom_field_registry, jira_issue, attachment_paths_by_name:)
                             .merge(system_field_cf_attrs(jira_issue, attachment_paths_by_name:))

      original_estimate_seconds = jira_issue.payload.dig("fields", "timetracking", "originalEstimateSeconds")
      remaining_estimate_seconds = jira_issue.payload.dig("fields", "timetracking", "remainingEstimateSeconds")

      # fixVersions and versions can be hidden in Jira Field Configuration
      # then they are absent in the API payload as well
      target_versions =
        jira_issue
          .payload["fields"]["fixVersions"]
          &.map { |v| v.fetch("id") }
          .then do |origin_ids|
            Import::JiraVersion
              .where(jira_import: @jira_import, origin_id: origin_ids)
              .filter_map { |jira_version| @jira_import.find_op_leg(jira_version) }
          end
      observed_in_versions =
        jira_issue.payload["fields"]["versions"]
          &.map { |v| v.fetch("id") }
          .then do |origin_ids|
            Import::JiraVersion
              .where(jira_import: @jira_import, origin_id: origin_ids)
              .filter_map { |jira_version| @jira_import.find_op_leg(jira_version) }
          end

      category_ids = category_ids_for(jira_issue)

      service_call =
        WorkPackages::CreateService
          .new(user: author || @system_user, contract_class: EmptyContract)
          .call(
            project:,
            subject: jira_issue.payload["fields"]["summary"],
            description: Import::JiraWikiMarkupConverter.new(jira_issue.payload["fields"]["description"] || "",
                                                             attachment_paths_by_name:).convert,
            attachment_ids:,
            type:,
            priority:,
            status:,
            assigned_to:,
            reporter:,
            target_versions:,
            observed_in_versions:,
            sprint: sprint_for(jira_issue),
            story_points: @story_points_field.value(jira_issue),
            start_date: nil,
            due_date:,
            # Otherwise SetAttributesService moves the due date to the next working day.
            ignore_non_working_days: due_on_non_working_day?(due_date),
            estimated_hours: (original_estimate_seconds / 3600.0 if original_estimate_seconds),
            remaining_hours: (remaining_estimate_seconds / 3600.0 if remaining_estimate_seconds),
            skip_semantic_id_allocation: true,
            category_ids_replacements: category_ids,
            **label_attrs(jira_issue),
            external_links: external_links(jira_issue),
            **custom_field_attrs
          )
      raise service_call.message unless service_call.success?

      work_package = service_call.result
      identifier = jira_issue.payload["key"]
      _, sequence_number = identifier.split("-")
      work_package.update_columns(
        sequence_number:,
        identifier:,
        origin_source: "jira_data_center",
        origin_id: jira_issue.origin_id,
        origin_host: @jira_base_url,
        origin_url: "#{@jira_base_url}/browse/#{identifier}"
      )
      work_package_id = work_package.id
      aliases_from_history = jira_issue
                               .payload["changelog"]["histories"]
                               .flat_map { |i| i["items"] }
                               .select { |i| i["field"] == "Key" }
                               .flat_map do |i|
        [
          { identifier: i["toString"], work_package_id: },
          { identifier: i["fromString"], work_package_id: }
        ]
      end
      aliases = work_package.alias_rows_for_sequence_number(sequence_number)
      aliases.concat(aliases_from_history)
      aliases.uniq!
      work_package.semantic_aliases.upsert_all(aliases,
                                               on_duplicate: :skip,
                                               unique_by: :identifier)

      create_reference!(op_leg: work_package, jira_leg: jira_issue, jira_import: @jira_import, uses_existing: false)
      create_work_package_history(work_package, jira_issue, project, attachment_paths_by_name)
      create_watchers(work_package, jira_issue, project)
      work_package
    end

    def resolve_users(jira_issue:)
      author_key = jira_issue.payload.dig("fields", "creator", "key")
      author = find_user(author_key)
      reporter_key = jira_issue.payload.dig("fields", "reporter", "key")
      reporter = find_user(reporter_key)
      assignee_key = jira_issue.payload.dig("fields", "assignee", "key")
      assigned_to = find_user(assignee_key)
      [author, reporter, assigned_to]
    end

    def sprint_for(jira_issue)
      origin_id = @sprint_field.current_sprint_id(jira_issue)
      return if origin_id.nil?

      @sprints_by_origin_id ||= {}
      @sprints_by_origin_id.fetch(origin_id) do
        jira_sprint = Import::JiraSprint.find_by(jira_import: @jira_import, origin_id:)
        @sprints_by_origin_id[origin_id] = jira_sprint && @jira_import.find_op_leg(jira_sprint)
      end
    end

    def category_ids_for(jira_issue)
      jira_issue.payload.dig("fields", "components")
        &.map { |c| c.fetch("id") }
        &.then do |origin_ids|
          Import::JiraComponent
            .where(jira_import: @jira_import, origin_id: origin_ids)
            .filter_map { |jc| @jira_import.find_op_leg(jc)&.id }
        end || []
    end

    def due_on_non_working_day?(due_date)
      due_date.present? && working_days.non_working?(due_date)
    end

    def working_days
      @working_days ||= WorkPackages::Shared::WorkingDays.new
    end

    def prepare_attachments(jira_issue, project)
      # When there are several attachments with the same name, Jira uses the most recent one. Sorting here
      # guarantees it comes last and overwrites the older ones in attachment_paths_by_name.
      payloads = (jira_issue.payload.dig("fields", "attachment") || [])
                   .sort_by { |payload| attached_at(payload) || Time.zone.at(0) }
      attachment_ids = payloads.map { |payload| prepare_attachment(jira_issue, project, payload) }
      attachment_paths_by_name = payloads.zip(attachment_ids).to_h do |payload, id|
        [payload["filename"], attachment_content_path(id)]
      end

      [attachment_ids, attachment_paths_by_name]
    end

    def attachment_content_path(id)
      ::API::V3::Utilities::PathHelper::ApiV3Path.attachment_content(id)
    end

    def prepare_attachment(jira_issue, project, payload)
      with_log_context(jira_object_type: "attachment", jira_object_id_or_name: payload["filename"]) do
        author = find_user(payload.dig("author", "key"))
        create_members(project, author)
        attachment = create_prepared_attachment(payload, author || @system_user)

        jira_attachment =
          Import::JiraAttachment.create!(
            jira_import: @jira_import,
            jira_project_id: jira_issue.jira_project_id,
            jira_issue:,
            origin_id: payload["id"],
            payload:
          )

        create_reference!(op_leg: attachment, jira_leg: jira_attachment, jira_import: @jira_import, uses_existing: false)

        attachment.id
      end
    end

    def create_prepared_attachment(payload, author)
      service_call =
        Attachments::PrepareImportService
          .new(user: author, contract_class: EmptyContract)
          .call(
            filename: payload["filename"],
            filesize: payload["size"],
            content_type: payload["mimeType"],
            created_at: attached_at(payload)
          )

      raise service_call.message unless service_call.success?

      service_call.result
    end

    def attached_at(payload)
      Time.zone.parse(payload["created"].to_s)
    end

    def match_attachment_updated_at_to_created_at(attachment_ids)
      Attachment.where(id: attachment_ids).update_all("updated_at = created_at")
    end

    # rubocop:disable-next Metrics/AbcSize
    def create_work_package_history(work_package, jira_issue, project, attachment_paths_by_name)
      journal_service = Import::JiraImportJournals.new(work_package:, attachment_paths_by_name:)

      jira_created_at = jira_issue.payload.dig("fields", "created")
      jira_updated_at = jira_issue.payload.dig("fields", "updated")
      journal_service.set_creation_time(date_time: jira_created_at)

      history = jira_issue.payload.dig("changelog", "histories")
      journal_service.add_history(history:) if history.present?

      comments = jira_issue.payload.dig("fields", "comment", "comments") || []
      comments.each do |comment|
        with_log_context(jira_object_type: "comment", jira_object_id_or_name: comment["created"]) do
          Rails.logger.debug "Adding comment"
          key = comment.dig("author", "key")
          with_log_context(author: key) do
            author = find_user(key)
            create_members(project, author)
            journal_service.add_comment(comment:, user: author || User.system)
          end
        end
      end

      journal_service.call

      # Preserve Jira's updated_at timestamp on the work package.
      # The migration journal will be added later (after relations are set) and will restore this timestamp.
      work_package.update_column(:updated_at, Time.zone.parse(jira_updated_at.to_s)) if jira_updated_at.present?
    end

    def create_watchers(work_package, jira_issue, project)
      watchers = jira_issue.payload.fetch("watchers", [])
      return unless watchers.any?

      users = watchers.filter_map { find_imported_user(it["key"]) }
      return unless users.any?

      create_members(project, users)
      Watcher.insert_all(watchers_insert_data(users, work_package), unique_by: :index_watchers_on_user_id_and_watchable)
    end

    def watchers_insert_data(users, work_package)
      users.map do |user|
        { user_id: user.id, watchable_type: work_package.class.name, watchable_id: work_package.id }
      end
    end
  end
end
