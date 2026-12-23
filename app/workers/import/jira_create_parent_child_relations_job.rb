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
  class JiraCreateParentChildRelationsJob < ProgressableJob
    include Import::JiraJobLogging

    EPIC_LINK_FIELD_SCHEMA = "com.pyxis.greenhopper.jira:gh-epic-link"
    MAX_STALE_RETRIES = 3

    def text
      jira_project_name = Import::JiraProject.find(arguments[1]).payload["name"]
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title", jira_project_name:)
    end

    # rubocop:disable-next Metrics/AbcSize
    def progress
      jira_import = Import::JiraImport.find(arguments[0])
      cursor = jira_import.get_job_cursor(self)
      if cursor.present?
        issues = Import::JiraIssue.where(jira_import_id: jira_import.id, jira_project_id: arguments[1])
        total = issues.count
        current = issues.where(id: ..cursor).count
        percentage = total.zero? ? 100.0 : (current.to_f / total * 100).round(2)
        { current:, total:, percentage: }
      else
        { current: 0, total: 0, percentage: 0 }
      end
    end

    def build_enumerator(jira_import_id, jira_project_id, cursor:)
      @jira_import = Import::JiraImport.find(jira_import_id)
      @jira_base_url = @jira_import.jira.url
      @epic_link_field_ids = find_epic_link_field_ids
      @epic_key_to_issue_map = build_epic_key_map

      cursor ||= @jira_import.get_job_cursor(self)
      enumerator_builder.active_record_on_records(
        Import::JiraIssue.where(jira_import_id:, jira_project_id:),
        cursor:
      )
    end

    def build_epic_key_map
      JiraAgileFields::Epic
        .from_staged_fields(@jira_import)
        .epic_issues(Import::JiraIssue.where(jira_import: @jira_import))
        .index_by { |issue| issue.payload["key"] }
    end

    def each_iteration(jira_issue, _jira_import_id, _jira_project_id)
      jira_issue_key = jira_issue.payload["key"]
      with_log_context(jira_issue_key:) do
        Journal::NotificationConfiguration.with(false) do
          Journal::EventConfiguration.with(false) do
            set_subtask_parent(jira_issue)
            link_to_epic(jira_issue)
            link_epic_children(jira_issue)
            @jira_import.set_job_cursor(self, jira_issue.id)
          end
        end
      end
    end

    private

    def find_epic_link_field_ids
      Import::JiraField
        .where(jira_import: @jira_import)
        .where("payload #>> '{schema,custom}' = ?", EPIC_LINK_FIELD_SCHEMA)
        .pluck(:origin_id)
    end

    # rubocop:disable-next Metrics/AbcSize
    def set_subtask_parent(jira_issue)
      parent_data = jira_issue.payload.dig("fields", "parent")
      return if parent_data.blank?

      parent_jira_id = parent_data["id"]
      return if parent_jira_id.blank?

      parent_jira_issue = Import::JiraIssue.find_by(jira_import: @jira_import, origin_id: parent_jira_id)

      if parent_jira_issue.nil?
        Rails.logger.warn "Parent Jira issue #{parent_jira_id} not found for subtask #{jira_issue.origin_id}"
        return
      end

      child_wp = @jira_import.find_op_leg(jira_issue)
      parent_wp = @jira_import.find_op_leg(parent_jira_issue)

      if child_wp.nil? || parent_wp.nil?
        Rails.logger.warn "Work packages not found for subtask hierarchy: " \
                          "child=#{child_wp&.formatted_id}, parent=#{parent_wp&.formatted_id}"
        return
      end

      set_parent(child_wp, parent_wp)
    end

    def link_to_epic(jira_issue)
      epic_key = extract_epic_key(jira_issue)
      return if epic_key.blank?

      child_wp = @jira_import.find_op_leg(jira_issue)
      return if child_wp.nil?
      return if child_wp.parent_id.present?

      epic_wp = find_epic_work_package(epic_key)
      if epic_wp.nil?
        Rails.logger.warn "Epic #{epic_key} not found for issue #{jira_issue.payload['key']}"
        return
      end

      set_parent(child_wp, epic_wp)
    end

    def extract_epic_key(jira_issue)
      @epic_link_field_ids.each do |field_id|
        value = jira_issue.payload.dig("fields", field_id)
        return value if value.present?
      end
      nil
    end

    def find_epic_work_package(epic_key)
      epic_jira_issue = @epic_key_to_issue_map[epic_key]

      return @jira_import.find_op_leg(epic_jira_issue) if epic_jira_issue

      WorkPackage.find_by_display_id(epic_key)
    end

    def link_epic_children(jira_issue)
      child_ids = jira_issue.payload["epicChildIds"]
      return if child_ids.blank?

      epic_wp = @jira_import.find_op_leg(jira_issue)
      return if epic_wp.nil?

      child_ids.each do |child_origin_id|
        link_child_by_origin_id(child_origin_id, epic_wp)
      end
    end

    def link_child_by_origin_id(child_origin_id, epic_wp)
      child_wp = find_child_work_package(child_origin_id)

      return if child_wp.nil?
      return if child_wp.parent_id.present?

      set_parent(child_wp, epic_wp)
    end

    def find_child_work_package(child_origin_id)
      child_jira_issue = Import::JiraIssue.find_by(jira_import: @jira_import, origin_id: child_origin_id)

      if child_jira_issue
        @jira_import.find_op_leg(child_jira_issue)
      else
        WorkPackage.find_by(origin_source: "jira_data_center", origin_id: child_origin_id, origin_host: @jira_base_url)
      end
    end

    def set_parent(child_wp, parent_wp, retries: 0)
      unless can_link_across_projects?(child_wp, parent_wp)
        log_skipped_cross_project_relation(child_wp, parent_wp)
        return
      end

      Rails.logger.debug { "Setting parent of #{child_wp.formatted_id} to #{parent_wp.formatted_id}" }
      update_parent_preserving_timestamps(child_wp, parent_wp)
    rescue ActiveRecord::StaleObjectError
      handle_stale_object_error(child_wp, parent_wp, retries)
    end

    def can_link_across_projects?(child_wp, parent_wp)
      child_wp.project_id == parent_wp.project_id || Setting.cross_project_work_package_relations?
    end

    def log_skipped_cross_project_relation(child_wp, parent_wp)
      Rails.logger.warn "Skipping cross-project parent-child relation: " \
                        "child #{child_wp.formatted_id} (project #{child_wp.project.identifier}) " \
                        "cannot be linked to parent #{parent_wp.formatted_id} (project #{parent_wp.project.identifier}) " \
                        "because cross_project_work_package_relations is disabled"
    end

    def update_parent_preserving_timestamps(child_wp, parent_wp)
      child_updated_at = child_wp.updated_at
      parent_updated_at = parent_wp.updated_at

      ActiveRecord::Base.transaction do
        update_parent!(child_wp, parent_wp)
        restore_updated_at(child_wp, parent_wp, child_updated_at, parent_updated_at)
      end
    end

    def update_parent!(child_wp, parent_wp)
      call = WorkPackages::UpdateService
        .new(user: User.system, model: child_wp, contract_class: EmptyContract)
        .with_state(bulk_duplicate_in_progress: true)
        .call(parent_id: parent_wp.id)

      raise call.message if call.failure?
    end

    def handle_stale_object_error(child_wp, parent_wp, retries)
      child_wp.reload
      return if child_wp.parent_id.present?

      raise ActiveRecord::StaleObjectError.new(child_wp, :update) if retries >= MAX_STALE_RETRIES

      set_parent(child_wp, parent_wp, retries: retries + 1)
    end

    def restore_updated_at(child_wp, parent_wp, child_updated_at, parent_updated_at)
      WorkPackage.where(id: child_wp.id).update_all(updated_at: child_updated_at)
      WorkPackage.where(id: parent_wp.id).update_all(updated_at: parent_updated_at)
    end
  end
end
