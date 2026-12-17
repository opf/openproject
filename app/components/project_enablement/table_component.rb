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
  class TableComponent < OpPrimer::BorderBoxTableComponent
    columns :name
    main_column :name

    attr_reader :definition

    def initialize(rows:, definition:, filtered:)
      super(rows:)

      @definition = definition
      @filtered = filtered
    end

    def container_id = "project-enablement-table"

    def container_data
      {
        controller: "sortable-lists sortable-lists--list sortable-lists--menu-source",
        sortable_lists__menu_source_url_value: definition.path(:menu),
        sortable_lists__menu_source_menu_label_key_value: "js.project_enablement.action_menu.menu_label",
        sortable_lists_sortable_lists__menu_source_outlet: "##{container_id}",
        sortable_lists_selection_enabled_value: true,
        sortable_lists_drag_disabled: true,
        sortable_lists_announcement_scope_value: "js.project_enablement.selection",
        sortable_lists_sortable_lists__list_outlet: "##{container_id}",
        sortable_lists_sortable_lists__item_outlet: "##{container_id} [data-controller~='sortable-lists--item']",
        sortable_lists__list_type_value: RowComponent::SELECTION_TYPE,
        sortable_lists__list_accepted_type_value: RowComponent::SELECTION_TYPE,
        sortable_lists__list_name_value: Project.model_name.human(count: 2),
        "sortable-lists--list-rows-container-element": ":scope > .#{rows_container_class}"
      }
    end

    def headers
      [[:name, { caption: Project.model_name.human }]]
    end

    def has_actions? = true

    def mobile_title = Project.model_name.human(count: 2)

    def pagination_params
      { params: definition.route_params.merge(action: "index"), turbo_action: "advance" }
    end

    # Inviting the admin to add a project reads as a lie when they have just searched for one:
    # the table is empty because of the filter, not because the object is enabled nowhere.
    def blank_title
      definition.t(@filtered ? "empty_state.no_results" : "empty_state.title")
    end

    def blank_description
      @filtered ? I18n.t(:no_results_title_text) : definition.t("empty_state.description")
    end

    def blank_icon = :project
  end
end
