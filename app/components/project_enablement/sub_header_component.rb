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
  class SubHeaderComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers

    CLEAR_BUTTON_ID = "project-enablement-filters-clear-button"

    def initialize(definition:, query:)
      super()

      @definition = definition
      @query = query
    end

    private

    attr_reader :definition, :query

    def name_filter_key = ProjectEnablement::ControllerActions::NAME_FILTER_KEY

    def name_filter_value = query.find_active_filter(name_filter_key.to_sym)&.values&.first

    def name_filter_attributes
      {
        "filter-name": name_filter_key,
        "filter-type": "string",
        "filter-operator": "~",
        "filter--filters-form-target": "simpleFilter filterValueContainer simpleValue"
      }
    end

    def toggle_all_label
      definition.t(definition.enabled_for_all? ? "disable_all" : "enable_all")
    end

    def toggle_all_arguments
      {
        scheme: :secondary,
        tag: :a,
        label: toggle_all_label,
        leading_icon: definition.enabled_for_all? ? :"x-circle" : :"check-circle",
        href: definition.path(:enable_all, value: definition.enabled_for_all? ? "0" : "1"),
        test_selector: "project-enablement-toggle-all",
        data: { turbo_method: :post, turbo_stream: true }
      }
    end
  end
end
