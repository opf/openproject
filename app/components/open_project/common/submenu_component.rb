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
    class SubmenuComponent < ApplicationComponent
      SELECTED_ID = :submenu_selected

      def initialize(sidebar_menu_items: nil, searchable: false, create_btn_options: nil)
        super()
        @sidebar_menu_items = sidebar_menu_items || []
        @searchable = searchable
        @create_btn_options = create_btn_options
        @nav_list = SidebarNavList.build(
          heading: I18n.t(:label_submenu),
          selected_item_id: SELECTED_ID
        )
      end

      def render?
        @sidebar_menu_items.present?
      end

      def before_render
        top_level_sidebar_menu_items.first&.children&.each { add_menu_item(@nav_list, it, counter_scheme: :primary) }

        nested_sidebar_menu_items.each do |group|
          @nav_list.with_item(label: group.header, expanded: true, test_selector: "op-submenu--title") do |parent|
            group.children.each { add_menu_item(parent, it, counter_scheme: :secondary) }
          end
        end
      end

      private

      def top_level_sidebar_menu_items
        @sidebar_menu_items.filter { |menu_item| menu_item.header.nil? }
      end

      def nested_sidebar_menu_items
        @sidebar_menu_items.filter { |menu_item| menu_item.header.present? && menu_item.children.any? }
      end

      def add_menu_item(list, menu_item, counter_scheme:)
        list.with_item(**item_arguments(menu_item)) do |item|
          item.with_leading_visual_icon(icon: menu_item.icon) if menu_item.icon
          add_counter(item, menu_item, scheme: counter_scheme)
          render(LabelComponent.new(menu_item:))
        end
      end

      def item_arguments(menu_item)
        {
          href: menu_item.href,
          # A non-matching id stops NavList falling back to current_page? for unselected items.
          selected_by_ids: [menu_item.selected ? SELECTED_ID : :unselected],
          label_classes: "filter-target-visible-text",
          data: { filter__filter_list_target: "searchItem" },
          test_selector: "op-submenu--item-action"
        }
      end

      def add_counter(item, menu_item, scheme:)
        return unless menu_item.count

        item.with_trailing_visual_counter(count: menu_item.count, scheme:, round: true, hide_if_zero: true,
                                          test_selector: "op-submenu--item-count")
      end
    end
  end
end
