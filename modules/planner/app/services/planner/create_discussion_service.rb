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
  # Starts a discussion with its first message. Nothing is created if the message can't be shared with those
  # it mentions.
  class CreateDiscussionService
    def initialize(user:, work_package:)
      @user = user
      @work_package = work_package
    end

    def call(message:, text_anchor:, restricted: false, pin: false)
      return failure("message_missing") if message.blank?
      return failure("text_not_found") if text_anchor.quote.blank? || !text_anchor.valid?

      discussion = Discussion.new(user:, work_package:, restricted:, text_anchor:, title: title(message, text_anchor))
      return failure("not_allowed") unless discussion.open_to_messages_of?(user)

      create(discussion, message:, pin:)
    end

    private

    attr_reader :user, :work_package

    def title(message, text_anchor)
      MessageTitle.for(message).presence || text_anchor.quote.truncate(MessageTitle::MAX_LENGTH)
    end

    def create(discussion, message:, pin:)
      posting = PostMessageService.new(user:, discussion:)
      call = nil

      ApplicationRecord.transaction do
        discussion.save!
        call = posting.post(message)
        call = PinDiscussionService.new(user:, discussion:).call if call.success? && pin
        raise ActiveRecord::Rollback if call.failure?
      end

      posting.notify if call.success?
      call.tap { it.result = discussion }
    end

    def failure(error) = ServiceResult.failure(message: I18n.t("planner.errors.#{error}"))
  end
end
