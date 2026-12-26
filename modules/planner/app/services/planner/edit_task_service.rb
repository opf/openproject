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
  class EditTaskService
    def initialize(user:, task:)
      @user = user
      @task = task
    end

    def call(subject:, description:, due_date:, remind_at_date:, remind_at_time:, work_package: nil)
      call = nil

      ApplicationRecord.transaction do
        call = update(subject:, description:, due_date: due_date.presence)
        call = RemindService.new(user:, task:).call(date: remind_at_date, time: remind_at_time) if call.success?
        TaskLink.create_with(work_package:).find_or_create_by!(user:, task:) if call.success? && work_package

        raise ActiveRecord::Rollback if call.failure?
      end

      call
    end

    private

    attr_reader :user, :task

    def update(**attributes)
      WorkPackages::UpdateService
        .new(user:, model: task)
        .call(start_date: nil, duration: nil, ignore_non_working_days: true, **attributes)
    end
  end
end
