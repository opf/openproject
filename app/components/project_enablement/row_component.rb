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
  class RowComponent < OpPrimer::BorderBoxRowComponent
    SELECTION_TYPE = "project_enablement"

    alias_method :project, :model

    def row_data
      {
        test_selector: "project-enablement-row-#{project.id}",
        controller: "sortable-lists--item contextual-action-menu",
        sortable_lists__item_id_value: project.id,
        sortable_lists__item_type_value: SELECTION_TYPE,
        sortable_lists__item_label_value: project.name
      }
    end

    def row_tabindex = 0

    def row_aria = project.archived? ? {} : { keyshortcuts: "Shift+F10" }

    def name
      render(::Projects::InfoLineComponent.new(project:))
    end

    def button_links
      project.archived? ? [] : [action_menu]
    end

    private

    def action_menu
      render(
        Primer::Alpha::ActionMenu.new(
          menu_id: RowMenuComponent.menu_id(project),
          src: table.definition.path(:menu, ids: [project.id], invoker_id: project.id),
          anchor_align: :end,
          test_selector: "project-enablement-row-menu"
        )
      ) do |menu|
        menu.with_show_button(icon: "kebab-horizontal",
                              "aria-label": t("js.project_enablement.action_menu.menu_label", count: 1),
                              scheme: :invisible)
      end
    end
  end
end
