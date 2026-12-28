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
  # Capacity is purely user-driven: the system-wide `Setting.working_days` is
  # intentionally NOT consulted, because a user's `UserWorkingHours` already
  # encodes which weekdays they work (a zero-minute weekday is a non-working day
  # for them). A day's capacity is zero when the user works zero minutes that
  # weekday, the day falls inside one of the user's `UserNonWorkingTime` ranges,
  # or the day is a global `NonWorkingDay` (holiday). Otherwise it is the
  # weekday's minutes from the `UserWorkingHours` record valid on that date,
  # scaled by the record's `availability_factor`.
  class WorkingTimeCalendar
    WDAY_TO_COLUMN = UserWorkingHours::DAY_ABBR_INDEX.invert.freeze

    # `global_non_working_days`, `working_hours` and `non_working_ranges` let a
    # caller iterating several users load them once for all users instead of per
    # user. They may cover a wider span than `range` (only dates within `range`
    # are consulted); `working_hours` must be ordered by `valid_from`. Each one
    # omitted is fetched here.
    def initialize(user:, range:, global_non_working_days: nil, working_hours: nil, non_working_ranges: nil)
      @user = user
      @range = range
      @working_hours = working_hours || UserWorkingHours.for_user(user).order(:valid_from).to_a
      @global_non_working_days = global_non_working_days || NonWorkingDay.for_dates(range).pluck(:date).to_set
      @non_working_ranges = non_working_ranges || load_non_working_ranges(range)
      @capacities = {}
    end

    def capacity_on(date)
      @capacities[date] ||= compute_capacity(date)
    end

    def each_day
      return enum_for(:each_day) unless block_given?

      @range.each { |date| yield date, capacity_on(date) }
    end

    def total
      @range.sum { |date| capacity_on(date) }
    end

    private

    def load_non_working_ranges(range)
      UserNonWorkingTime
        .for_user(@user)
        .overlapping(range)
        .map { |nwt| nwt.start_date..nwt.end_date }
    end

    def compute_capacity(date)
      return 0 if @global_non_working_days.include?(date)
      return 0 if non_working?(date)

      working_hours = working_hours_for(date)
      return 0 if working_hours.nil?

      minutes = working_hours.public_send(WDAY_TO_COLUMN.fetch(date.wday))
      return 0 if minutes.zero?

      (minutes * working_hours.availability_factor / 100.0).round
    end

    def non_working?(date)
      @non_working_ranges.any? { |nwt_range| nwt_range.cover?(date) }
    end

    # The applicable schedule is the most recent one effective on or before the
    # date (mirrors UserWorkingHours.valid_for_date, but batched over the range).
    def working_hours_for(date)
      @working_hours.reverse_each.find { |working_hours| working_hours.valid_from <= date }
    end
  end
end
