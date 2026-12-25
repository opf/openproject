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
  # Adds a message to a to-do. Those its owner mentions get access first, as they could not be mentioned
  # otherwise.
  class PostMessageService
    def initialize(user:, link:)
      @user = user
      @link = link
    end

    def call(message)
      message = message.to_s.strip
      call = nil

      ApplicationRecord.transaction do
        call = share_with_mentioned(message).bind { add_note(message) }
        raise ActiveRecord::Rollback if call.failure?
      end

      call
    end

    private

    attr_reader :user, :link

    def add_note(message) = AddWorkPackageNoteService.new(user:, work_package: link.task).call(message)

    def share_with_mentioned(message)
      newly_mentioned(message).each do |recipient|
        call = ShareTodoService.new(user:).call(task: link.task, recipient:)
        return call if call.failure?
      end

      ServiceResult.success
    end

    def newly_mentioned(message)
      return [] unless user == link.user && Sharing.available?

      User.where(id: mentioned_ids(message)).where.not(id: Sharing.new(link).participants.map(&:id))
    end

    def mentioned_ids(message)
      Nokogiri::HTML5.fragment(message).css("mention[data-type='user']").pluck("data-id")
    end
  end
end
