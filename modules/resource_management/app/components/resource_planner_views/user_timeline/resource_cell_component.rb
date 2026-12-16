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

module ResourcePlannerViews
  module UserTimeline
    class ResourceCellComponent < ApplicationComponent
      include OpPrimer::ComponentHelpers
      include AvatarHelper

      def initialize(user:, overbooked: false, schedule_missing: false,
                     scheduled_minutes: nil, capacity_minutes: nil,
                     project: nil, resource_planner: nil, view: nil)
        super
        @user = user
        @overbooked = overbooked
        @schedule_missing = schedule_missing
        @scheduled_minutes = scheduled_minutes
        @capacity_minutes = capacity_minutes
        @project = project
        @resource_planner = resource_planner
        @view = view
      end

      private

      attr_reader :user

      def overbooked? = @overbooked

      def schedule_missing? = @schedule_missing

      def working_time? = @capacity_minutes&.positive?

      def no_working_time? = @capacity_minutes&.zero?

      def scheduled_hours = @scheduled_minutes / 60.0

      def capacity_hours = @capacity_minutes / 60.0

      def no_working_time_message
        t("resource_management.user_timeline.no_working_time")
      end

      def overbooked_label
        t("resource_management.user_timeline.overbooked")
      end

      def no_work_schedule_message
        t("resource_management.user_timeline.no_work_schedule")
      end

      def no_work_schedule_tooltip_id
        "user-timeline-no-schedule-#{user.id}"
      end

      # Built as HTML so only the department is bold.
      def details
        segments = []
        segments << tag.b(department_name) if department_name.present?
        segments << job_title if job_title.present?
        return if segments.empty?

        safe_join(segments, " - ")
      end

      def department_name
        user.department&.name
      end

      def job_title
        user.job_title
      end
    end
  end
end
