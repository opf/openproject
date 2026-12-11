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

module API
  module V3
    module WorkPackages
      class WorkPackageAggregationGroup < ::API::Decorators::AggregationGroup
        def initialize(group_key, count, query:, current_user:, sums: nil)
          @sums = sums

          super(group_key, count, query:, current_user:)
        end

        property :sums,
                 exec_context: :decorator,
                 getter: ->(*) {
                   ::API::V3::WorkPackages::WorkPackageSumsRepresenter.create(sums, current_user) if sums
                 },
                 render_nil: false

        link :groupBy do
          converted_name = convert_attribute(query.group_by_column.group_by_column_name || query.group_by_column.name)

          {
            href: api_v3_paths.query_group_by(converted_name),
            title: query.group_by_column.caption
          }
        end

        def has_sums?
          sums.present?
        end

        attr_reader :sums

        def value
          if query.group_by_column.name == :done_ratio
            represented ? "#{represented}%" : nil
          else
            super
          end
        end

        private

        def group_element_label(element)
          return super unless weighted_item_list_group?

          element.try(:label) || super
        end

        def weighted_item_list_group?
          return @weighted_item_list_group if defined?(@weighted_item_list_group)

          @weighted_item_list_group = query.group_by_column.try(:custom_field)&.field_format_weighted_item_list?
        end
      end
    end
  end
end
