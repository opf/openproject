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

module ResourcePlannerViews::WorkPackageList
  class RowComponent < ::OpPrimer::BorderBoxRowComponent
    include ResourceManagement::PlannerRoutes
    include SortableLists::MoveMenu

    alias_method :work_package, :model

    def row_data
      return {} unless manual?

      {
        controller: "sortable-lists--item",
        sortable_lists__item_target: "preview",
        sortable_lists__item_id_value: work_package.id,
        sortable_lists__item_type_value: ResourceWorkPackageList::SORTABLE_LIST_TYPE,
        sortable_lists__item_label_value: work_package.subject
      }
    end

    def row_css_id
      "resource-work-package-row-#{work_package.id}" if manual?
    end

    def subject
      return subject_content unless manual?

      flex_layout(align_items: :center) do |row|
        row.with_column(mr: 2) do
          render(Primer::OpenProject::DragHandle.new(data: { sortable_lists__item_target: "handle" }))
        end
        row.with_column(flex: 1) { subject_content }
      end
    end

    def subject_content
      safe_join(
        [
          render(WorkPackages::InfoLineComponent.new(work_package:, show_status: true)),
          render(
            Primer::Beta::Link.new(
              href: helpers.url_for(controller: "/work_packages", action: "show", id: work_package),
              font_weight: :bold,
              underline: false
            )
          ) { work_package.subject }
        ]
      )
    end

    # Only rendered on a global planner, where the table carries the column.
    def project
      render(
        Primer::Beta::Link.new(
          href: helpers.project_overview_path(work_package.project),
          color: :muted,
          underline: false
        )
      ) { work_package.project.name }
    end

    def priority
      return if work_package.priority.blank?

      render(
        Primer::Beta::Text.new(
          tag: :span,
          classes: class_names("__hl_dot_small", helpers.hl_dot_class("priority", work_package.priority))
        )
      ) { work_package.priority.name }
    end

    def dates
      return if work_package.start_date.blank? && work_package.due_date.blank?

      render(WorkPackages::HighlightedDateComponent.new(work_package:))
    end

    def allocation
      render(ResourceAllocations::ProgressComponent.new(work_package:, allocations:))
    end

    def allocated_members
      return render(Primer::Beta::Text.new(color: :muted)) { allocation_placeholder } if allocations.empty?

      render(AllocatedMembersComponent.new(allocations:, visible_principal_ids: table.visible_principal_ids))
    end

    def button_links
      [context_menu]
    end

    private

    def allocations
      @allocations ||= table.allocations_for(work_package)
    end

    def allocation_placeholder
      I18n.t("resource_management.work_package_list.allocation_placeholder")
    end

    def context_menu
      render(Primer::Alpha::ActionMenu.new) do |menu|
        menu.with_show_button(icon: "kebab-horizontal",
                              "aria-label": t("resource_management.work_package_list.context_menu.label"),
                              scheme: :invisible)

        see_allocation_item(menu)
        edit_total_work_item(menu) if allowed_to_edit_work?
        add_user_group_item(menu)

        if manual?
          with_move_submenu(menu)
          remove_item(menu)
        else
          add_filter_criteria_item(menu)
        end
      end
    end

    def see_allocation_item(menu)
      menu.with_item(
        label: t("resource_management.work_package_list.context_menu.see_allocation"),
        tag: :a,
        href: work_package_allocations_path(table.project, work_package),
        content_arguments: { data: { controller: "async-dialog" } }
      ) do |item|
        item.with_leading_visual_icon(icon: :hourglass)
      end
    end

    def edit_total_work_item(menu)
      menu.with_item(
        label: t("resource_management.work_package_list.context_menu.edit_total_work"),
        tag: :a,
        href: edit_planner_view_work_package_progress_path(table.resource_planner, table.view, work_package),
        content_arguments: { data: { controller: "async-dialog" } }
      ) do |item|
        item.with_leading_visual_icon(icon: :pencil)
      end
    end

    def add_user_group_item(menu)
      menu.with_item(label: t("resource_management.work_package_list.context_menu.add_user_group"),
                     disabled: true) do |item|
        item.with_leading_visual_icon(icon: :"person-add")
      end
    end

    def add_filter_criteria_item(menu)
      menu.with_item(label: t("resource_management.work_package_list.context_menu.add_filter_criteria"),
                     disabled: true) do |item|
        item.with_leading_visual_icon(icon: :plus)
      end
    end

    def remove_item(menu)
      menu.with_item(
        label: t("resource_management.work_package_list.context_menu.remove"),
        scheme: :danger,
        href: remove_planner_view_work_package_path(table.resource_planner, table.view, work_package.id),
        form_arguments: {
          method: :delete,
          data: { turbo_confirm: t("resource_management.work_package_list.context_menu.remove_confirmation") }
        }
      ) do |item|
        item.with_leading_visual_icon(icon: :trash)
      end
    end

    def manual?
      table.manual?
    end

    def allowed_to_edit_work?
      User.current.allowed_in_project?(:edit_work_packages, work_package.project)
    end
  end
end
