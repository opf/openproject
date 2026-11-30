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
    include Import::JiraProjectIssuesJob

    STATUS_CATEGORY_MAPPING = {
      "undefined" => nil,
      "new" => "to_do",
      "indeterminate" => "in_progress",
      "done" => "closed"
    }.freeze

    on_complete do
      # Update project.wp_sequence_counter to max sequence_number found in migrated from jira work_packages
      # or 0 in case there are no work_packages in the project.
      Project
        .where(id: @project.id)
        .update_all(["wp_sequence_counter = (SELECT COALESCE(MAX(sequence_number), 0) " \
                     "FROM work_packages WHERE project_id = ?)", @project.id])
      allow_multiple_active_sprints
      tagged_log("jira_import_id:#{arguments[0]}",
                 "jira_project_id:#{jira_project_key(arguments[1])}", "jira_object_type:project") do
        Rails.logger.debug "Creating work packages finished"
      end
    end

    def text
      jira_project_name = Import::JiraProject.find(arguments[1]).payload["name"]
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title", jira_project_name:)
    end

    # rubocop:disable-next Metrics/AbcSize
    def build_enumerator(jira_import_id, jira_project_id, cursor:)
      jira_project = jira_project(jira_project_id)
      tagged_log("jira_import_id:#{jira_import_id}",
                 "jira_project_id:#{jira_project.payload['key']}",
                 "jira_object_type:project") do
        Rails.logger.debug "Creating work packages started"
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
        @type_variants_service = Import::JiraTypeVariants::ApplyService.new(user: @system_user, jira_import: @jira_import)

        setup_resolution_date_cf(jira_project)
        @sprint_field = Import::JiraIssueSprintField.from_staged_fields(@jira_import)

        cursor ||= @jira_import.get_job_cursor(self)
        enumerator_builder.active_record_on_records(
          Import::JiraIssue.where(jira_import_id:, jira_project_id:),
          cursor: cursor
        )
      end
    end

    # rubocop:disable-next Metrics/AbcSize
    def each_iteration(jira_issue, _jira_import_id, _jira_project_id)
      jira_issue_key = jira_issue.payload["key"]
      tagged_log("jira_import_id:#{_jira_import_id}",
                 "jira_project_id:#{jira_project_key(_jira_project_id)}",
                 "jira_issue_key:#{jira_issue_key}") do
        Journal::NotificationConfiguration.with(false) do
          Journal::EventConfiguration.with(false) do
            ActiveRecord::Base.transaction do
              type = create_type(jira_issue)
              type_variant = type_variant(type)
              status = create_status(jira_issue)
              ensure_type_has_status(type_variant, status)
              ensure_type_has_custom_fields(type_variant, jira_issue)
              priority = create_priority(jira_issue) || IssuePriority.default || IssuePriority.active.first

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
      custom_fields << @resolution_date_cf if @resolution_date_cf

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

    def create_type(jira_issue)
      issue_type = jira_issue.payload["fields"]["issuetype"]
      name = issue_type["name"]
      type, uses_existing = find_or_create_resource(Type, name, jira_object_type: "issueType") { create_new_type(name) }

      jira_issue_type = Import::JiraIssueType.find_by!(origin_id: issue_type["id"], jira_import_id: @jira_import.id)
      create_reference!(op_leg: type, jira_leg: jira_issue_type, jira_import: @jira_import, uses_existing:)
      type
    end

    def create_new_type(name)
      service_call = WorkPackageTypes::CreateService
                       .new(user: @system_user)
                       .call(name:)
      raise service_call.message unless service_call.success?

      service_call.result
    end

    def type_variant(type)
      service_call = @type_variants_service.call(type:, project: @project)
      raise service_call.message if service_call.failure?

      service_call.result
    end

    # rubocop:disable-next Metrics/AbcSize
    def create_status(jira_issue)
      issue_status = jira_issue.payload["fields"]["status"]
      resolution = @jira_import.exclude_resolution_fields? ? nil : jira_issue.payload["fields"]["resolution"]
      name = status_name(issue_status, resolution)
      status, uses_existing = find_or_create_resource(Status, name, jira_object_type: "status") do
        jira_category_key = issue_status.dig("statusCategory", "key")
        Status.create!(name:, category: STATUS_CATEGORY_MAPPING[jira_category_key])
      end

      jira_status = Import::JiraStatus.find_by!(origin_id: issue_status["id"], jira_import_id: @jira_import.id)
      create_reference!(op_leg: status, jira_leg: jira_status, jira_import: @jira_import, uses_existing:)
      status
    end

    def status_name(issue_status, resolution)
      return issue_status["name"] if resolution.blank?

      "#{issue_status['name']} - #{resolution['name']}"
    end

    def create_priority(jira_issue)
      issue_priority = jira_issue.payload["fields"]["priority"]
      return if issue_priority.blank?

      name = issue_priority["name"]
      priority, uses_existing = find_or_create_resource(IssuePriority, name, jira_object_type: "priority") do
        IssuePriority.create!(name:)
      end
      jira_priority = Import::JiraPriority.find_by!(origin_id: issue_priority["id"], jira_import_id: @jira_import.id)
      create_reference!(op_leg: priority, jira_leg: jira_priority, jira_import: @jira_import, uses_existing:)
      priority
    end

    def find_or_create_resource(klass, name, jira_object_type:)
      Rails.logger.tagged("jira_object_type:#{jira_object_type}", "jira_object_id_or_name:#{name}") do
        resource = find_resource(klass, name)
        return [resource, true] if resource

        OpenProject::Mutex.with_advisory_lock(klass, resource_lock_key(klass, name), transaction: true) do
          # Skip the query cache because another job may have created the record while this one waited for the lock
          # and the cache would still say it doesn't exist.
          resource = klass.uncached { find_resource(klass, name) }
          return [resource, true] if resource

          Rails.logger.debug { "Creating #{klass.name}" }
          [yield, false]
        end
      end
    end

    def find_resource(klass, name)
      resource = klass.find_by("LOWER(name) = LOWER(?)", name)
      Rails.logger.debug { "Found existing #{klass.name}" } if resource
      resource
    end

    def resource_lock_key(klass, name)
      "jira_import_create_#{klass.name.underscore}_#{name.parameterize(separator: '_')}"
    end

    def ensure_type_has_status(type_variant, status)
      return if type_has_status?(type_variant, status)

      workflow = type_variant.workflow
      OpenProject::Mutex.with_advisory_lock_transaction(workflow) do
        next if Status.uncached { type_has_status?(type_variant, status) }

        JiraWorkflowTransitions.allow_all_status_transitions(@project_role, workflow)
      end
    end

    def type_has_status?(type_variant, status)
      type_variant.statuses(include_default: true).exists?(status.id)
    end

    def ensure_type_has_custom_fields(type_variant, jira_issue)
      return if type_has_custom_fields?(type_variant, jira_issue)

      form = type_variant.form_configuration
      OpenProject::Mutex.with_advisory_lock_transaction(form, WorkPackageTypes::FormConfiguration::LayoutLock::SUFFIX) do
        type_variant.reload
        new_custom_fields = new_custom_fields_in_type(jira_issue, type_variant, @custom_field_registry)
        next if new_custom_fields.empty?

        update_custom_fields_in_type(type_variant, new_custom_fields)
      end
    end

    def type_has_custom_fields?(type_variant, jira_issue)
      new_custom_fields_in_type(jira_issue, type_variant, @custom_field_registry).empty?
    end

    def setup_resolution_date_cf(jira_project)
      return if @jira_import.exclude_resolution_fields?

      custom_field = system_field_custom_field("resolutiondate")
      return unless custom_field
      return unless has_issues_with_resolution_date?(jira_project)

      @resolution_date_cf = custom_field
    end

    def has_issues_with_resolution_date?(jira_project)
      Import::JiraIssue
        .where(jira_import_id: @jira_import.id, jira_project_id: jira_project.id)
        .with_field_set("resolutiondate")
        .exists?
    end

    def resolution_date_cf_attrs(jira_issue)
      return {} unless @resolution_date_cf

      raw = jira_issue.payload.dig("fields", "resolutiondate")
      return {} if raw.blank?

      { @resolution_date_cf.attribute_getter => Time.zone.parse(raw).iso8601 }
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

    def update_workflows(type_variant)
      Rails.logger.tagged("jira_object_type:issueType", "jira_object_id_or_name:#{type_variant.name}") do
        call = Workflows::BulkUpdateService
                  .new(role: @project_role, workflow: type_variant.workflow, tab: "always")
                  .call(all_status_transitions)
        if call.failure?
          Rails.logger.error call.message
          raise call.message
        end
      end
    end

    def all_status_transitions
      statuses = Status.all
      row = statuses.to_h { |status| [status.id.to_s, ["always"]] }
      statuses.to_h { |status| [status.id.to_s, row] }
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

      # required because otherwise project.types does not include type and then wp creation fails.
      project.reload

      due_date = jira_issue.payload.dig("fields", "duedate")&.to_date
      author_key = jira_issue.payload.dig("fields", "creator", "key")
      author = find_user(author_key)
      assignee_key = jira_issue.payload.dig("fields", "assignee", "key")
      assigned_to = find_user(assignee_key)
      [author, assigned_to].uniq.compact.each { |member| create_member(project, member) }

      custom_field_attrs = collect_custom_field_attributes(custom_field_registry, jira_issue, attachment_paths_by_name:)
                             .merge(resolution_date_cf_attrs(jira_issue))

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
            target_versions:,
            observed_in_versions:,
            sprint: sprint_for(jira_issue),
            start_date: nil,
            due_date:,
            # Otherwise SetAttributesService moves the due date to the next working day.
            ignore_non_working_days: due_on_non_working_day?(due_date),
            estimated_hours: (original_estimate_seconds / 3600.0 if original_estimate_seconds),
            remaining_hours: (remaining_estimate_seconds / 3600.0 if remaining_estimate_seconds),
            skip_semantic_id_allocation: true,
            **label_attrs(jira_issue),
            **custom_field_attrs
          )
      unless service_call.success?
        Rails.logger.error service_call.message
        raise service_call.message
      end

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

    def sprint_for(jira_issue)
      origin_id = @sprint_field.current_sprint_id(jira_issue)
      return if origin_id.nil?

      @sprints_by_origin_id ||= {}
      @sprints_by_origin_id.fetch(origin_id) do
        jira_sprint = Import::JiraSprint.find_by(jira_import: @jira_import, origin_id:)
        @sprints_by_origin_id[origin_id] = jira_sprint && @jira_import.find_op_leg(jira_sprint)
      end
    end

    def allow_multiple_active_sprints
      return if @project.allow_multiple_active_sprints? || !Sprint.for_project(@project).active.many?

      @project.update!(allow_multiple_active_sprints: true)
      tagged_log("jira_import_id:#{@jira_import.id}", "jira_project_id:#{@project.identifier}", "jira_object_type:sprint") do
        Rails.logger.warn "Project #{@project.identifier} has several active sprints, multiple active sprints are allowed"
      end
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
      Rails.logger.tagged("jira_object_type:attachment", "jira_object_id_or_name:#{payload['filename']}") do
        author = find_user(payload.dig("author", "key"))
        create_member(project, author)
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

      unless service_call.success?
        Rails.logger.error service_call.message
        raise service_call.message
      end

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
        Rails.logger.tagged("jira_object_type:comment", "jira_object_id_or_name:#{comment['created']}") do
          Rails.logger.debug "Adding comment"
          key = comment.dig("author", "key")
          Rails.logger.tagged("author:#{key}") do
            author = find_user(key)
            create_member(project, author)
            journal_service.add_comment(comment:, user: author || User.system)
          end
        end
      end

      journal_service.call
      journal_service.add_migration_entry(updated_at: jira_updated_at)
    end

    def create_watchers(work_package, jira_issue, project)
      watchers = jira_issue.payload.fetch("watchers", [])
      return unless watchers.any?

      users = watchers.filter_map { find_imported_user(it["key"]) }
      return unless users.any?

      users.each { create_member(project, it) }
      Watcher.insert_all(watchers_insert_data(users, work_package), unique_by: :index_watchers_on_user_id_and_watchable)
    end

    def watchers_insert_data(users, work_package)
      users.map do |user|
        { user_id: user.id, watchable_type: work_package.class.name, watchable_id: work_package.id }
      end
    end
  end
end
