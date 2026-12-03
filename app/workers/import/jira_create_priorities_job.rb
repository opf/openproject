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
  class JiraCreatePrioritiesJob < ApplicationJob
    include Import::JiraJobLogging

    self.jira_object_type = "priority"

    def text
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title")
    end

    def perform(jira_import_id)
      @jira_import = Import::JiraImport.find(jira_import_id)

      used_priorities.each do |origin_id, name|
        with_log_context(jira_object_id_or_name: name) { find_or_create_priority(origin_id, name) }
      end
    end

    private

    def used_priorities
      Import::JiraIssue
        .where(jira_import_id: @jira_import.id)
        .with_field_set("priority")
        .distinct
        .pluck(Arel.sql("payload #>> '{fields,priority,id}'"), Arel.sql("payload #>> '{fields,priority,name}'"))
    end

    def find_or_create_priority(origin_id, name)
      JiraNamedRecords.find_or_create(IssuePriority, name, jira_leg: jira_priority(origin_id), jira_import: @jira_import) do
        IssuePriority.create!(name:)
      end
    end

    def jira_priority(origin_id)
      Import::JiraPriority.find_by!(origin_id:, jira_import_id: @jira_import.id)
    end
  end
end
