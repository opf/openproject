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
      class CreateService < ::BaseServices::Create
        protected

        def persist(service_result)
          item = service_result.result
          item.place_under(item.parent, before: item.sort_order)

          if item.persisted?
            item.reload
          else
            service_result.success = false
            service_result.errors = item.errors
          end

          service_result
        end

        def after_perform(service_result)
          item = service_result.result
          service_result.merge!(RebuildPositionCacheService.new(user:, model: item, contract_class: EmptyContract).call)
          update_other_defaults(item) if item.default_value?
          return service_result if item.project.nil?

          service_result.merge!(
            ProjectSpecificValues::EnableRequiredValuesService.new(model: item.root.custom_field).call(project: item.project)
          )
        end

        def instance_class
          CustomField::Hierarchy::Item
        end

        private

        def update_other_defaults(item)
          custom_field = item.root.custom_field
          unless custom_field.multi_value?
            custom_field.hierarchy_root.descendants.where.not(id: item.id).update_all(default_value: false)
          end
          custom_field.touch
        end
      end
    end
  end
end
