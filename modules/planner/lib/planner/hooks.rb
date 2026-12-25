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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Planner
  class Hooks < ::OpenProject::Hook::ViewListener
    # Read by the project selectors, which list this project first.
    def view_layouts_base_html_meta(_context = {})
      id = User.current.logged? && Project.personal_workspace_of(User.current)&.id
      tag.meta(name: "pinned_project", content: id) if id
    end

    def user_menu_dialog_content_after(context = {})
      return unless User.current.logged? && OpenProject::FeatureDecisions.planner_active?

      context[:hook_caller].render(MySpaceMenuComponent.new)
    end

    def view_work_package_relations_tab_top(context = {})
      context[:hook_caller].render(
        PrivateTodosComponent.new(work_package: context[:work_package], user: User.current)
      )
    end
  end
end
