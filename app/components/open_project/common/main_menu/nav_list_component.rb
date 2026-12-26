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

module OpenProject
  module Common
    module MainMenu
      class NavListComponent < ApplicationComponent
        include MenuItemBuilder

        def initialize(entries:, project:, selected_item_id:, heading:, descend_names: [], **system_arguments)
          super()
          @entries = entries
          @project = project
          @descend_names = descend_names
          @selected_item_id = selected_item_id
          @nav_list = SidebarNavList.build(heading:, **system_arguments)
        end

        def render?
          @entries.any?
        end

        def before_render
          @entries.each { add_item(it) }
        end

        def call
          render(@nav_list)
        end

        private

        attr_reader :project

        def add_item(entry)
          presentation = OpenProject::Menu::ItemPresentation.new(entry, project:)
          sidebar_arguments = SidebarNavList.item_arguments(selected: entry.selected_by?(@selected_item_id))

          add_list_item(@nav_list, **presentation.arguments, **sidebar_arguments, data: { name: entry.name }) do |item|
            presentation.add_trailing_visual(item)
            add_descend_action(item, entry.node) if @descend_names.include?(entry.name)
          end
        end

        def add_descend_action(item, node)
          item.with_trailing_action(
            icon: :"arrow-right",
            tooltip_direction: :e,
            aria: { label: I18n.t(:label_go_forward, module: node.html_options[:title] || node.caption(project)) },
            data: { action: "menus--main#descend", menus__main_name_param: node.name }
          )
        end
      end
    end
  end
end
