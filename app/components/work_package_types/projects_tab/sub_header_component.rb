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

module WorkPackageTypes
  module ProjectsTab
    class SubHeaderComponent < ApplicationComponent
      include OpPrimer::ComponentHelpers
      include OpTurbo::Streamable
      include WorkPackageTypes::VariantRoutes

      def initialize(type:, variant:, query:, wizard: false)
        super()

        @type = type
        @variant = variant
        @query = query
        @wizard = wizard
      end

      def filters_form_attributes
        {
          controller: "filter--filters-form",
          "filter--filters-form-turbo-stream-request-value": true,
          "filter--filters-form-clear-button-id-value": clear_button_id,
          "filter--filters-form-current-filters-value": serialized_filters,
          "filter--filters-form-url-path-name-value": (variant_creation_wizard_projects_path(variant) if wizard?)
        }.compact
      end

      def name_filter_attributes
        {
          "filter-name": name_filter_key,
          "filter-type": "string",
          "filter-operator": "~",
          "filter--filters-form-target": "simpleFilter filterValueContainer simpleValue"
        }
      end

      def name_filter_key = ::Queries::Projects::Filters::NameAndIdentifierFilter.key.to_s

      def serialized_filters
        OpPrimer::QuickFilter.serialize(query.filters).to_json
      end

      def name_filter_value = query.find_active_filter(name_filter_key.to_sym)&.values&.first

      def clear_button_id = "type-projects-filters-clear-button"

      # A type still being created has no other variant to filter by.
      def variant_filter_available? = variant.default? && !wizard?

      def variant_filter_component
        VariantFilterComponent.new(type:, variant:, query:)
      end

      private

      attr_reader :type, :variant, :query

      def wizard? = @wizard

      def wizard_params = wizard? ? { wizard: true } : {}

      def add_path = new_link_variant_projects_path(variant, **wizard_params)

      def toggle_all_path
        enable_all_variant_projects_path(variant, value: enabled_everywhere? ? "0" : "1", **wizard_params)
      end

      def toggle_all_label
        enabled_everywhere? ? I18n.t("types.edit.projects.disable_all") : I18n.t("types.edit.projects.enable_all")
      end

      def toggle_all_icon = enabled_everywhere? ? :"x-circle" : :"check-circle"

      def toggle_all_available? = variant.default?

      def enabled_everywhere?
        return @enabled_everywhere unless @enabled_everywhere.nil?

        @enabled_everywhere = ::Project.visible_including_archived.where.not(id: variant.projects.select(:id)).none?
      end
    end
  end
end
