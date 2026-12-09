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

module CustomFields
  module Hierarchy
    module Items
      class UpdateService < ::BaseServices::Update
        protected

        def after_validate(service_result)
          item = service_result.result
          @weight_changed = item.weight_changed?
          @parent_changed = item.parent_id_changed?
          @default_value_changed = item.default_value_changed?

          service_result
        end

        def persist(service_result)
          item = service_result.result
          return super unless item.parent_id_changed? || item.sort_order_changed?

          item.place_under(item.parent, before: requested_position(item))

          if item.errors.any?
            service_result.success = false
            service_result.errors = item.errors
            return service_result
          end

          service_result.merge!(RebuildPositionCacheService.new(user:, model: item, contract_class: EmptyContract).call)
        end

        def after_perform(service_result)
          item = service_result.result
          custom_field = item.root.custom_field

          if @weight_changed
            service_result.merge!(
              RecalculateValuesService
                .new(user:, model: custom_field, contract_class: EmptyContract)
                .call(item_ids: [item.id])
            )
          end

          if @parent_changed
            projects_below(item).find_each do |project|
              service_result.merge!(ProjectSpecificValues::EnableRequiredValuesService.new(model: custom_field).call(project:))
            end
          end

          update_other_defaults(item, custom_field) if @default_value_changed

          service_result
        end

        private

        def update_other_defaults(item, custom_field)
          if item.default_value? && !custom_field.multi_value?
            custom_field.hierarchy_root.descendants.where.not(id: item.id).update_all(default_value: false)
          end
          custom_field.touch
        end

        def projects_below(item)
          Project.where(id: item.self_and_descendants.where.not(project_id: nil).select(:project_id))
        end

        def requested_position(item)
          item.sort_order unless item.parent_id_changed?
        end
      end
    end
  end
end
