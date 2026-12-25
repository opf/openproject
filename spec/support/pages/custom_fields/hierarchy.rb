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

require "support/pages/page"

module Pages
  module CustomFields
    class Hierarchy < Page
      def path
        case @tab
        when "values"
          "/admin/settings/work_package_custom_fields/#{@custom_field.id}/items"
        when "projects"
          "/admin/settings/work_package_custom_fields/#{@custom_field.id}/projects"
        else
          "/admin/settings/work_package_custom_fields/#{@custom_field.id}/edit"
        end
      end

      def add_custom_field_state(custom_field)
        @custom_field = custom_field
      end

      def switch_tab(tab)
        @tab = tab.downcase

        within_test_selector("custom_field_detail_header") do
          click_on tab
        end
      end

      def expect_tab(tab)
        @tab = tab.downcase

        within_test_selector("custom_field_detail_header") do
          expect(page).to have_css("a[href='#{path}']", text: tab, aria: { current: "page" })
        end
      end

      def expect_items_in_order(*labels)
        labels.each_with_index do |label, index|
          expect(page).to have_css("#{item_row_selector}:nth-child(#{index + 1})", text: label)
        end
        expect(page).to have_css(item_row_selector, count: labels.size)
        expect(page).to have_no_css("[data-sortable-lists-busy]")
      end

      def drag_item(label, after:)
        target = item_row(after)
        height = target.native.rect.height

        drag_handle_to(label, target:, offset_y: ((height / 2) - [6, height / 4].min).round)
      end

      def drag_item_to_list_header(label)
        drag_handle_to(label, target: page.find("[data-controller~='sortable-lists--list'] > .Box-header"))
      end

      def drag_handle_to(label, target:, offset_y: 0)
        handle = item_row(label).find(:button, accessible_name: I18n.t("drag_handle.button_drag"))

        perform_native_drag(source: handle, target:, offset_y:)

        expect(page).to have_no_css("[data-pdnd-honey-pot]", wait: 2, visible: :all)
      end

      def item_row(label)
        page.find(item_row_selector, text: label)
      end

      def item_row_selector
        "[data-controller~='sortable-lists--item']"
      end

      def open_action_menu_for(label)
        within_test_selector("op-custom-fields--hierarchy-item", text: label) do
          within_test_selector("op-hierarchy-item--action-menu") do
            click_on
          end
        end
      end
    end
  end
end
