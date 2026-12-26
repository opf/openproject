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
  # Adds a discussion to the user's own to-dos, once. Ticking the to-do off does not resolve the discussion.
  class PinDiscussionService
    def initialize(user:, discussion:)
      @user = user
      @discussion = discussion
    end

    def call
      link = TaskLink.find_by(user:, discussion:)
      return create_todo unless link
      return ServiceResult.success(result: link.task) unless link.task.closed?

      CompleteTaskService.new(user:, work_package: link.task).call(done: false)
    end

    private

    attr_reader :user, :discussion

    def create_todo
      ProjectService.new(user).call.bind do |project|
        CreateTaskService
          .new(user:, project:)
          .call(subject: discussion.title, work_package: discussion.work_package, discussion:)
      end
    end
  end
end
