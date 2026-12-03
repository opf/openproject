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
  class JiraCreateStatusesJob < ApplicationJob
    include Import::JiraJobLogging

    CATEGORY_MAPPING = {
      "undefined" => nil,
      "new" => "to_do",
      "indeterminate" => "in_progress",
      "done" => "closed"
    }.freeze

    self.jira_object_type = "status"

    def text
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title")
    end

    def perform(jira_import_id)
      @jira_import = Import::JiraImport.find(jira_import_id)

      used_statuses.each do |origin_id, name, category_key|
        with_log_context(jira_object_id_or_name: name) { find_or_create_status(origin_id, name, category_key) }
      end
    end

    private

    def used_statuses
      statuses = jira_statuses_with_resolutions.map do |origin_id, name, category_key, resolution_name|
        [origin_id, status_name(name, resolution_name), category_key]
      end
      statuses.uniq
    end

    def jira_statuses_with_resolutions
      Import::JiraIssue
        .where(jira_import_id: @jira_import.id)
        .distinct
        .pluck(Arel.sql("payload #>> '{fields,status,id}'"),
               Arel.sql("payload #>> '{fields,status,name}'"),
               Arel.sql("payload #>> '{fields,status,statusCategory,key}'"),
               Arel.sql("payload #>> '{fields,resolution,name}'"))
    end

    def status_name(name, resolution_name)
      JiraNamedRecords.status_name(name, resolution_name, exclude_resolution: @jira_import.exclude_resolution_fields?)
    end

    def find_or_create_status(origin_id, name, category_key)
      JiraNamedRecords.find_or_create(Status, name, jira_leg: jira_status(origin_id), jira_import: @jira_import) do
        Status.create!(name:, category: CATEGORY_MAPPING[category_key])
      end
    end

    def jira_status(origin_id)
      Import::JiraStatus.find_by!(origin_id:, jira_import_id: @jira_import.id)
    end
  end
end
