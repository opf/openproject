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
  class Overbooking
    def initialize(users:)
      @users = users
    end

    def allocation_ids
      @allocation_ids ||= ResourceAllocation.allocated.where(principal: @users).overbooked.pluck(:id).to_set
    end

    def dates_by_user_id
      @dates_by_user_id ||= entries.group_by(&:user_id)
                                   .transform_values { |user_entries| user_entries.map(&:allocated_on).uniq.sort }
    end

    def dates_of(allocation)
      dates_by_allocation_id.fetch(allocation.id, [])
    end

    private

    def dates_by_allocation_id
      @dates_by_allocation_id ||= entries.group_by(&:resource_allocation_id)
                                         .transform_values { |allocation_entries| allocation_entries.map(&:allocated_on).sort }
    end

    # Every entry on a day the same user works overtime, whichever allocation the
    # overtime itself belongs to.
    def entries
      @entries ||= ScheduledEntry
                     .where(user: @users)
                     .where("(user_id, allocated_on) IN (?)", overtime_days)
                     .select(:user_id, :resource_allocation_id, :allocated_on)
                     .to_a
    end

    def overtime_days
      ScheduledEntry.where(user: @users).with_overtime.select(:user_id, :allocated_on)
    end
  end
end
