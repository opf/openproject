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

module ResourceManagement
  module UserTimeline
    class ResourcesController < FeedsController
      def index
        overbooked = overbooked_principal_ids
        scheduled = scheduled_principal_ids
        preload_user_details

        resources = users.map.with_index do |user, index|
          {
            id: user.id,
            title: user.name,
            order: index,
            extendedProps: {
              html: render_cell(user, overbooked: overbooked.include?(user.id),
                                      schedule_missing: scheduled.exclude?(user.id))
            }
          }
        end

        render json: { resources: }
      end

      private

      def overbooked_principal_ids
        ResourceAllocation.allocated
                          .where(principal_id: scheduled_principal_ids)
                          .overbooked
                          .distinct
                          .pluck(:principal_id)
                          .to_set
      end

      # Eager-load everything the resource cell reads off each user, so rendering
      # the rows stays a fixed number of queries regardless of the user count.
      def preload_user_details
        ActiveRecord::Associations::Preloader
          .new(records: users, associations: [:departments, { custom_values: :custom_field }])
          .call
      end

      def utilization
        return unless visible_range

        @utilization ||= ResourceAllocations::Utilization.new(users:, range: visible_range)
      end

      def render_cell(user, overbooked:, schedule_missing:)
        ResourcePlannerViews::UserTimeline::ResourceCellComponent
          .new(user:, overbooked:, schedule_missing:,
               scheduled_minutes: utilization&.scheduled_minutes(user),
               capacity_minutes: utilization&.capacity_minutes(user),
               project: @project, resource_planner: @resource_planner, view: @view)
          .render_in(view_context)
      end
    end
  end
end
