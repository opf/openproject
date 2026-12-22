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
  class TableComponent < ::OpPrimer::BorderBoxTableComponent
    include ResourceManagement::PlannerRoutes

    columns :subject, :priority, :dates, :allocation, :allocated_members

    mobile_columns :subject, :priority

    attr_reader :view, :project, :resource_planner, :visible_principal_ids

    def initialize(view:, project:, resource_planner:, allocations: {}, visible_principal_ids: nil, **)
      super(**)

      @view = view
      @project = project
      @resource_planner = resource_planner
      @allocations = allocations
      @visible_principal_ids = visible_principal_ids
    end

    def manual? = view.manually_picked?

    def container_id = "resource-planner-work-package-list"

    def container_data
      return {} unless manual?

      {
        controller: "sortable-lists sortable-lists--list",
        sortable_lists_move_url_template_value: move_url_template,
        sortable_lists_sortable_lists__list_outlet: "##{container_id}",
        sortable_lists_sortable_lists__item_outlet: "##{container_id} [data-controller~='sortable-lists--item']",
        sortable_lists__list_type_value: ResourceWorkPackageList::SORTABLE_LIST_TYPE,
        sortable_lists__list_accepted_type_value: ResourceWorkPackageList::SORTABLE_LIST_TYPE,
        sortable_lists__list_drop_position_value: "start",
        sortable_lists__list_name_value: view.name,
        sortable_lists__list_rows_container_element: ":scope > .#{rows_container_class}"
      }
    end

    # The allocations of a work package, taken from the page-wide map the
    # controller loaded; shared by the allocation progress and members columns.
    def allocations_for(work_package)
      @allocations[work_package.id] || []
    end

    main_column :subject

    def sortable? = false

    def has_actions? = true

    def mobile_title
      I18n.t("resource_management.work_package_list.mobile_title")
    end

    # A global planner spans projects, so the row has to say which one it is
    # looking at. Inside a project it would only repeat the page.
    def global? = project.nil?

    def headers
      @headers ||= [
        [:subject, { caption: WorkPackage.human_attribute_name(:subject) }],
        ([:project, { caption: WorkPackage.human_attribute_name(:project) }] if global?),
        [:priority, { caption: WorkPackage.human_attribute_name(:priority) }],
        [:dates, { caption: I18n.t("resource_management.work_package_list.columns.dates") }],
        [:allocation, { caption: I18n.t("resource_management.work_package_list.columns.allocation") }],
        [:allocated_members, { caption: I18n.t("resource_management.work_package_list.columns.allocated_members") }]
      ].compact
    end

    def columns
      @columns ||= headers.map(&:first)
    end

    def blank_title
      I18n.t("resource_management.work_package_list.blank.title")
    end

    def blank_description
      I18n.t("resource_management.work_package_list.blank.description")
    end

    private

    # Built from the route helper with a sentinel so relative-URL-root
    # installations keep working; {id} is expanded client-side.
    def move_url_template
      id_placeholder = "__id__"
      reorder_planner_view_work_package_path(resource_planner, view, id_placeholder).sub(id_placeholder, "{id}")
    end
  end
end
