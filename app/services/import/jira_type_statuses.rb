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
  # The statuses imported issue types need: those of their Jira workflows, even without an issue in them, and
  # those of their issues, whose names can include a resolution.
  class JiraTypeStatuses
    Entry = Data.define(:type_name, :origin_id, :name)

    def initialize(jira_import, jira_project: nil)
      @jira_import = jira_import
      @jira_project = jira_project
    end

    def entries
      @entries ||= (workflow_statuses + issue_statuses).uniq
    end

    def for_type(type_name)
      entries
        .select { it.type_name.casecmp?(type_name) }
        .map(&:name)
        .uniq
        .map { @jira_import.find_op_leg_by_name!(Status, it) }
        .uniq
        .sort
    end

    # New work packages start in the default status, and OpenProject doesn't allow a read-only one.
    def default_for_type(type_name)
      candidates = Status.where(id: for_type(type_name).map(&:id), is_readonly: false)
      candidates.to_do.first || candidates.first
    end

    private

    def workflow_statuses
      issue_rows.map { it.first(3) }.uniq.flat_map do |project_id, type_id, type_name|
        jira_status_names
          .slice(*@jira_import.workflow_status_ids(project_id, type_id))
          .map { |origin_id, name| Entry.new(type_name:, origin_id:, name:) }
      end
    end

    def issue_statuses
      issue_rows.map do |_project_id, _type_id, type_name, origin_id, name, resolution_name|
        Entry.new(type_name:, origin_id:, name: @jira_import.status_name(name, resolution_name))
      end
    end

    def issue_rows
      @issue_rows ||= Import::JiraIssue
        .where({ jira_import_id: @jira_import.id, jira_project: @jira_project }.compact)
        .joins(:jira_project)
        .distinct
        .pluck("jira_projects.origin_id",
               Arel.sql("jira_issues.payload #>> '{fields,issuetype,id}'"),
               Arel.sql("jira_issues.payload #>> '{fields,issuetype,name}'"),
               Arel.sql("jira_issues.payload #>> '{fields,status,id}'"),
               Arel.sql("jira_issues.payload #>> '{fields,status,name}'"),
               Arel.sql("jira_issues.payload #>> '{fields,resolution,name}'"))
    end

    def jira_status_names
      @jira_status_names ||= Import::JiraStatus
        .where(jira_import_id: @jira_import.id)
        .pluck(:origin_id, Arel.sql("payload ->> 'name'"))
        .to_h
    end
  end
end
