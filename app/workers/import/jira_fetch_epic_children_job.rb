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
  class JiraFetchEpicChildrenJob < ProgressableJob
    include JiraJobUtils
    include JiraJobLogging

    self.jira_object_type = "epicChildren"

    def text
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title")
    end

    def progress
      cursor = Import::JiraImport.find(arguments[0]).get_job_cursor(self)
      return { current: 0, total: 0, percentage: 0 } if cursor.blank?

      current, total = cursor.values_at("current", "total")
      percentage = (current.to_f / total * 100).round(2)
      { current:, total:, percentage: }
    end

    def build_enumerator(jira_import_id, cursor:)
      prepare_jira_import_ivars(jira_import_id)

      cursor ||= @jira_import.get_job_cursor(self)&.fetch("position")
      epics = epic_issues
      @total = epics.count
      @current = cursor ? epics.where(id: ..cursor).count : 0

      enumerator_builder.active_record_on_records(epics, cursor:)
    end

    def each_iteration(jira_issue, _jira_import_id)
      jira_issue_key = jira_issue.payload["key"]
      with_log_context(jira_issue_key:) do
        fetch_epic_children(jira_issue)
        @current += 1
        @jira_import.set_job_cursor(self, "position" => jira_issue.id, "current" => @current, "total" => @total)
      end
    end

    private

    # rubocop:disable-next Metrics/AbcSize
    def fetch_epic_children(jira_issue)
      epic_key = jira_issue.payload["key"]
      child_ids = []

      @jira_client.epic_issue_pages(epic_key).each do |issues, _response, _next_start_at|
        child_ids.concat(issues.map { |issue| issue["id"] })
      end

      Rails.logger.debug { "Fetched #{child_ids.size} children for epic #{epic_key}" }

      jira_issue.update!(payload: jira_issue.payload.merge("epicChildIds" => child_ids))
    rescue Import::JiraClient::UnsupportedEndpointError => e
      Rails.logger.warn "Could not fetch children for epic #{epic_key}: #{e.message}"
    end

    def epic_issues
      Import::JiraAgileFields::Epic
        .from_client(@jira_client)
        .epic_issues(Import::JiraIssue.where(jira_import_id: @jira_import.id))
    end
  end
end
