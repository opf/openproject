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
  module ResourcePlannerViews
    class WorkPackageList < ::Pages::Page
      attr_reader :resource_planner, :view

      def initialize(resource_planner, view)
        super()
        @resource_planner = resource_planner
        @view = view
      end

      def path
        project_resource_planner_view_path(resource_planner.project, resource_planner, view)
      end

      def drag(work_package, before:)
        target = row(before)

        wait_for_turbo_stream do
          perform_native_drag(source: drag_handle(work_package), target:, offset_y: -(target.native.rect.height / 4))
        end
      end

      def drag_onto_header(work_package)
        target = page.find(:columnheader, WorkPackage.human_attribute_name(:subject))

        wait_for_turbo_stream do
          perform_native_drag(source: drag_handle(work_package), target:)
        end
      end

      def move(work_package, direction_label)
        menu = open_controlled_menu(
          row(work_package).find(:button, accessible_name: I18n.t("resource_management.work_package_list.context_menu.label"))
        )
        submenu = open_controlled_menu(menu.find(:menuitem, I18n.t(:button_move), exact: true))

        wait_for_turbo_stream { submenu.find(:menuitem, direction_label, exact: true).click }
      end

      def expect_page_order(*work_packages)
        expected = work_packages.map { it.id.to_s }

        page.document.synchronize do
          found = page.all(:sortable_item, type: ResourceWorkPackageList::SORTABLE_LIST_TYPE)
                      .map { it[:"data-sortable-lists--item-id-value"] }
          raise Capybara::ExpectationNotMet, "Expected #{expected}, got #{found}" unless found == expected
        end
      end

      def expect_db_order(*work_packages)
        expect(view.query.ordered_work_packages.reorder(:position).pluck(:work_package_id, :position))
          .to eq(work_packages.each_with_index.map { |wp, index| [wp.id, index + 1] })
      end

      private

      def row(work_package)
        page.find(:sortable_item, work_package)
      end

      def drag_handle(work_package)
        row(work_package).find(:button, accessible_name: I18n.t("drag_handle.button_drag"))
      end

      def open_controlled_menu(button)
        button.click
        page.find(:menu, id: button["aria-controls"])
      end
    end
  end
end
