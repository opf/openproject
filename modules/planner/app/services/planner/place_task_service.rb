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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Planner
  class PlaceTaskService
    def initialize(work_package:, user: User.current)
      @work_package = work_package
      @user = user
    end

    # What is next is done in turn, so it queues up there, while the newest is on top of the backlog.
    def call(to:)
      place(to) do |placement|
        to == Placement::NEXT ? placement.move_to_bottom_of(to) : placement.move_to_top_of(to)
      end
    end

    # What it is waiting for is its reminder, if it has one.
    def defer(date:)
      return failure("planner.errors.defer_to_the_future") unless date&.after?(user.today)

      reminding.postpone(to: date).on_success { Placement.of(work_package).defer_until(date) }
    end

    def drop(to:, below: nil)
      place(to) do |placement|
        above = Placement.find_by(task: below, bucket: to) if below
        above ? placement.move_below(above) : placement.move_to_top_of(to)
      end
    end

    private

    attr_reader :work_package, :user

    def reminding = RemindService.new(user:, task: work_package)

    def place(bucket)
      return failure("planner.errors.unknown_target") unless bucket.in?(Placement::BUCKETS)

      reminding.remove.on_success { yield Placement.of(work_package) }
    end

    def failure(message) = ServiceResult.failure(result: work_package, message: I18n.t(message))
  end
end
