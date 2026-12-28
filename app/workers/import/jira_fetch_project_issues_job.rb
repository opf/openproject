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
  class JiraFetchProjectIssuesJob < ProgressableJob
    include JiraJobUtils
    include JiraJobLogging

    self.jira_object_type = "issue"

    def text
      jira_project_name = Import::JiraProject.find(arguments[1]).payload["name"]
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title", jira_project_name:)
    end

    def progress
      jira_import = Import::JiraImport.find(arguments[0])
      cursor = jira_import.get_job_cursor(self)
      if cursor.present?
        current = cursor["start_at"]
        total = cursor["total"]
        percentage = (current.to_f / total * 100).round(2)
        { current:, total:, percentage: }
      else
        { current: 0, total: 0, percentage: 0 }
      end
    end

    # rubocop:disable Metrics/AbcSize
    def build_enumerator(jira_import_id, jira_project_id, cursor:)
      project_key = jira_project_key(jira_project_id)
      prepare_jira_import_ivars(jira_import_id)

      cursor ||= @jira_import.get_job_cursor(self)
      start_at = cursor&.dig("start_at") || 0

      Enumerator.new do |yielder|
        loop do
          jql = "project = '#{project_key}' ORDER BY id ASC"
          response = @jira_client.issues(jql:, start_at:, max_results: 50)

          issues = response["issues"]
          total  = response["total"]

          break if issues.empty?

          start_at += issues.size
          new_cursor = { "start_at" => start_at, "total" => total }
          issues_and_cursor = { "issues" => issues, "cursor" => new_cursor }

          Rails.logger.debug { "Fetched #{start_at} of #{total} issues" }

          yielder.yield(
            issues_and_cursor,
            new_cursor
          )
        end
      end
    end

    def each_iteration(issues_and_cursor, jira_import_id, jira_project_id)
      issues = issues_and_cursor["issues"]
      issues.each do |payload|
        with_log_context(jira_issue_key: payload["key"]) do
          Rails.logger.debug "Fetched issue"
          fetch_missing_worklogs(payload)
          fetch_watchers(payload)
          fetch_remote_links(payload)
        end
      end
      issues_upsert_data = issues.map do |payload|
        {
          payload:,
          jira_project_id:,
          origin_id: payload.fetch("id"),
          jira_import_id:,
          created_at: @created_at,
          updated_at: @updated_at
        }
      end
      Import::JiraIssue.upsert_all(issues_upsert_data, unique_by: %i[jira_import_id origin_id])

      @jira_import.set_job_cursor(self, issues_and_cursor["cursor"])
    end
    # rubocop:enable Metrics/AbcSize

    private

    # Jira only returns 20 worklogs with an issue, so fetch the full list when there are more.
    def fetch_missing_worklogs(payload)
      worklog = payload.dig("fields", "worklog")

      return if worklog.blank? || worklog["total"] <= worklog["worklogs"].size

      worklog.merge!(@jira_client.issue_worklogs(payload.fetch("id")))
    end

    def has_watchers?(issue_payload)
      issue_payload.dig("fields", "watches", "watchCount").to_i > 0
    end

    def fetch_watchers(payload)
      return unless has_watchers?(payload)

      fetch_or_skip_if_not_found(payload, "watchers") { @jira_client.issue_watchers(it).fetch("watchers") }
    end

    def fetch_remote_links(payload)
      fetch_or_skip_if_not_found(payload, "remote_links") { @jira_client.issue_remote_links(it) }
    end

    def fetch_or_skip_if_not_found(payload, key)
      issue_id = payload.fetch("id")
      fetched = yield(issue_id)
      Rails.logger.debug { "Fetched #{fetched.size} #{key.humanize(capitalize: false)}" }
      payload[key] = fetched
    rescue JiraClient::ApiError => e
      raise unless e.status == 404

      Rails.logger.warn "#{key.humanize} for issue ID #{issue_id} not found (#{e.message}), skipping"
      payload[key] = []
    end
  end
end
