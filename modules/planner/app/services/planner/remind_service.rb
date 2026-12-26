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
  class RemindService
    DEFAULT_TIME = "09:00"

    def initialize(user:, task:)
      @user = user
      @task = task
    end

    def call(date:, time: nil)
      return remove if date.blank?

      remind_at = { remind_at_date: date, remind_at_time: time.presence || DEFAULT_TIME }

      if reminder
        Reminders::UpdateService.new(user:, model: reminder).call(remind_at)
      else
        Reminders::CreateService.new(user:).call(remindable: task, creator: user, **remind_at)
      end
    end

    def postpone(to:)
      return ServiceResult.success(result: task) unless reminder

      call(date: to.iso8601, time: reminder.remind_at.in_time_zone(user.time_zone).strftime("%H:%M"))
    end

    # Without it, nothing keeps the to-do waiting.
    def remove
      return ServiceResult.success(result: task) unless reminder

      Reminders::DeleteService.new(user:, model: reminder).call.on_success do
        placement = Placement.of(task)
        placement.move_to_top_of(Placement::BACKLOG) if placement.deferred?
      end
    end

    private

    attr_reader :user, :task

    def reminder = @reminder ||= task.reminders.upcoming_and_visible_to(user).last
  end
end
