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

module ::TeamPlanner
  class MenusController < ApplicationController
    before_action :find_project_by_project_id,
                  :authorize

    def show
      @submenu_menu_items = ::TeamPlanner::Menu.new(project: @project, params:).menu_items
      if User.current.allowed_in_project?(:manage_team_planner, @project) &&
        EnterpriseToken.allows_to?(:team_planner_view)
        @create_btn_options = { href: new_project_team_planners_path(@project),
                                module_key: "team_planner",
                                btn_text: I18n.t("team_planner.label_team_planner") }
      end

      render layout: nil
    end
  end
end
