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

module Boards
  class Menu < Submenu
    attr_reader :view_type, :project

    def initialize(project: nil, params: nil)
      @project = project
      @params = params

      super(view_type: nil, project:, params:)
    end

    def menu_items
      active_sprint_queries + super
    end

    def global_queries
      Boards::Grid.includes(:project)
                  .references(:project)
                  .where(project: @project)
                  .order(:name)
                  .pluck(:id, :name)
                  .map { |id, name| menu_item(title: name, query_params: query_params(id)) }
    end

    def starred_queries
      []
    end

    def active_sprint_queries
      return [] unless active_sprint_board?

      [menu_group(header: I18n.t("boards.label_active_queries"), children: active_sprint_items)]
    end

    def default_queries
      []
    end

    def custom_queries
      []
    end

    def selected?(query_params)
      query_params.all? { |key, value| value.to_s == params[key] }
    end

    def query_params(id)
      { id: }
    end

    def query_path(query_params)
      project_work_package_board_path(project, query_params)
    end

    private

    def active_sprint_board?
      OpenProject::FeatureDecisions.server_sprint_board_active? &&
        project.module_enabled?(:backlogs) &&
        User.current.allowed_in_project?(:view_sprints, project)
    end

    def active_sprint_items
      sprints = Sprint.for_project(project).visible.active.order_by_date

      if project.allow_multiple_active_sprints?
        sprints.map do |sprint|
          active_sprint_item(sprint, { sprint_id: sprint.id }, active_sprints_project_work_package_boards_path(project, sprint))
        end
      else
        [active_sprint_item(sprints.first, { active_sprint: true }, active_sprint_project_work_package_boards_path(project))]
      end
    end

    def active_sprint_item(sprint, query_params, href)
      menu_item(title: active_sprint_title(sprint), query_params:, href:)
    end

    def active_sprint_title(sprint)
      return I18n.t("boards.label_active_sprint") unless sprint

      I18n.t("boards.label_active_sprint_name", name: sprint.name)
    end
  end
end
