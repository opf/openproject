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
  class SprintBoardHeaderComponent < ApplicationComponent
    include CommonHelper
    include Redmine::I18n

    attr_reader :sprint, :project, :current_user

    def initialize(sprint:, project:, current_user: User.current)
      super()

      @sprint = sprint
      @project = project
      @current_user = current_user
    end

    private

    def title
      sprint&.name || t(:"boards.label_active_sprint")
    end

    def breadcrumb_items
      [{ href: project_overview_path(project), text: project.name },
       { href: project_work_package_boards_path(project), text: t(:"boards.label_boards") },
       sprint&.task_board_name || t(:"boards.label_active_sprint")]
    end

    def displayed_dates
      @displayed_dates ||= ::Sprints::DisplayedDates.new(sprint)
    end

    def goal_text
      @goal_text ||= sprint.goal_text_for(project)
    end

    def show_complete_sprint_action?
      ::Backlogs::Sprints::StartContract.can_start_or_complete?(user: current_user, sprint:)
    end

    def show_report_action?
      OpenProject::FeatureDecisions.sprint_reports_active?
    end
  end
end
