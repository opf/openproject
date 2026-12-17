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

module ProjectEnablement
  class RowMenuComponent < ApplicationComponent
    def self.menu_id(project) = "project-enablement-row-menu-#{project.id}"

    def initialize(definition:, invoker:, projects:)
      super()

      @definition = definition
      @invoker = invoker
      @projects = projects
    end

    def call
      render(Primer::Alpha::ActionMenu::List.new(menu_id: self.class.menu_id(@invoker), data: list_data)) do |list|
        list.with_item(
          label: remove_label,
          scheme: :danger,
          tag: :a,
          href: @definition.path(:removal, project_ids: @projects.map(&:id)),
          content_arguments: { data: { controller: "async-dialog" } }
        ) do |item|
          item.with_leading_visual_icon(icon: :trash)
        end
      end
    end

    private

    def remove_label
      @definition.t(@projects.many? ? "actions.remove_from_projects" : "actions.remove_from_project")
    end

    def list_data
      { sortable_lists__menu_source_target: "menu", sortable_lists_scope_count: @projects.size }
    end
  end
end
