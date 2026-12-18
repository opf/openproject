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

module ResourceAllocations
  class Utilization
    def initialize(users:, range:)
      @users = users
      @range = range
      @capacity_minutes = {}
    end

    def scheduled_minutes(user)
      scheduled_minutes_by_user.fetch(user.id, 0)
    end

    # Nil for a user without a working schedule, whose capacity is unknown.
    def capacity_minutes(user)
      working_hours = working_hours_by_user[user.id]
      return if working_hours.nil?

      @capacity_minutes[user.id] ||=
        WorkingTimeCalendar.new(user:, range: @range, working_hours:, global_non_working_days:,
                                non_working_ranges: non_working_ranges_by_user.fetch(user.id, []))
                           .total
    end

    private

    def working_hours_by_user
      @working_hours_by_user ||= UserWorkingHours.where(user: @users).order(:valid_from).group_by(&:user_id)
    end

    def non_working_ranges_by_user
      @non_working_ranges_by_user ||=
        UserNonWorkingTime.where(user: @users).overlapping(@range)
                          .group_by(&:user_id)
                          .transform_values { |times| times.map { |time| time.start_date..time.end_date } }
    end

    def global_non_working_days
      @global_non_working_days ||= NonWorkingDay.for_dates(@range).pluck(:date).to_set
    end

    def scheduled_minutes_by_user
      @scheduled_minutes_by_user ||= ScheduledEntry.where(user: @users, allocated_on: @range).group(:user_id).sum(:minutes)
    end
  end
end
