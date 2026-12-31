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

module Backlogs
  module SprintsHelper
    # Returns the appropriate path for a sprint based on its status, or nil if no link applies.
    def href_for_sprint(sprint, project)
      if active_sprint_board?(sprint)
        active_sprint_board_path(sprint, project)
      elsif sprint.active? && (board = sprint_board(sprint, project))
        project_work_package_board_path(project, board)
      elsif sprint.in_planning?
        project_backlogs_backlog_path(project, sprint_ids: [sprint.id.to_s].to_json)
      elsif sprint.completed?
        sprint_work_packages_path(sprint, project)
      end
    end

    private

    def sprint_board(sprint, project)
      @sprint_board ||= sprint.task_board_for(project)
    end

    def sprint_work_packages_path(sprint, project, extra_filters: [], timestamps: nil)
      default_columns = Setting.work_package_list_default_columns.map(&:to_s)

      query_props = {
        f: [{ n: "sprintId", o: "=", v: [sprint.id.to_s] }] + extra_filters,
        t: "position:asc",
        c: default_columns | ["sprint", *estimation_column(project)],
        is: false
      }
      if timestamps.present? && timestamps.any?(&:historic?)
        query_props[:ts] = API::V3::Utilities::PathHelper::ApiV3Path.timestamps_to_param_value(timestamps)
      end

      project_work_packages_path(project, query_props: query_props.to_json)
    end

    def estimation_column(project = self.project)
      if project.estimation_unit_story_points?
        "story_points"
      elsif project.estimation_unit_time?
        "estimated_hours"
      end
    end
  end
end
