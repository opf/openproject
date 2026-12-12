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

module Queries
  module Filters
    module Shared
      module CustomFields
        class Hierarchy < Base
          def ar_object_filter?
            true
          end

          def values=(values)
            super(custom_field.resolve_legacy_option_ids(Array(values)))
          end

          def autocomplete_options
            items = allowed_values.map do |name, id|
              path = name.split(" / ")
              { name: path.last, id:, depth: path.length - 1 }
            end

            # `values` are stored as strings while the item ids are integers, so
            # compare as strings to pre-select the current values (e.g. when
            # editing an existing filter).
            selected_ids = Array(values).map(&:to_s)

            {
              component: "opce-autocompleter",
              bindValue: "id",
              bindLabel: "name",
              hideSelected: true,
              defaultData: false,
              items:,
              model: items.select { |item| selected_ids.include?(item[:id].to_s) }
            }
          end

          def allowed_values
            return super unless custom_field.project_specific_values_supported?

            items = custom_field.hierarchy_root.self_and_descendants_preordered
                                .where(id: visible_items.select(:id))
                                .preload(:project)
                                .to_a
            name_projects = values_of_several_projects?(items)

            items.map do |item|
              path = item.ancestry_path(include_shorts_and_weights: true)
              [name_projects ? label_with_project(path, item) : path, item.id]
            end
          end

          def value_objects
            visible_items
              .where(id: @values)
              .map { |item| CustomField::Hierarchy::HierarchyItemAdapter.new(item:) }
          end

          protected

          def condition
            return super unless customized_strategy?

            operator_strategy.sql_for_customized(
              values_replaced,
              custom_field.id,
              Arel.sql(custom_field_context.customized_type),
              Arel.sql("#{custom_field_context.model.table_name}.id")
            )
          end

          private

          def customized_strategy?
            [::Queries::Operators::CustomFields::EqualsAll,
             ::Queries::Operators::CustomFields::NotEqualsAll].include?(operator_strategy)
          end

          def visible_items
            custom_field.visible_values_for(::User.current, within: projects_of_query)
          end
        end
      end
    end
  end
end
