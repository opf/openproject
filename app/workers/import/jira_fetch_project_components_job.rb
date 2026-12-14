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
  class JiraFetchProjectComponentsJob < ApplicationJob
    include JiraJobUtils
    include JiraJobLogging

    self.jira_object_type = "component"

    def text
      jira_project_name = Import::JiraProject.find(arguments[1]).payload["name"]
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title", jira_project_name:)
    end

    def perform(jira_import_id, jira_project_id)
      jira_project = jira_project(jira_project_id)
      prepare_jira_import_ivars(jira_import_id)

      components = @jira_client.project_components(project_id_or_key: jira_project.origin_id)

      return if components.empty?

      components_upsert_data = components.map do |payload|
        with_log_context(jira_object_id_or_name: payload["name"]) do
          Rails.logger.debug "Fetched project component"
        end
        {
          payload:,
          jira_project_id:,
          origin_id: payload.fetch("id"),
          jira_import_id:,
          created_at: @created_at,
          updated_at: @updated_at
        }
      end

      Import::JiraComponent.upsert_all(components_upsert_data, unique_by: %i[jira_import_id origin_id])

      Rails.logger.debug { "Fetched #{components.size} project components" }
    end
  end
end
