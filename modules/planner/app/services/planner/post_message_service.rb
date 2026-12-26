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
  # Adds a message to a discussion. Those its author mentions in a restricted one get access first.
  class PostMessageService
    def initialize(user:, discussion:)
      @user = user
      @discussion = discussion
    end

    def call(text)
      return failure("not_allowed") unless discussion.open_to_messages_of?(user)

      post(text).on_success { notify }
    end

    def post(text)
      text = text.to_s.gsub("\r\n", "\n").strip
      return failure("message_missing") if text.blank?

      strangers = newly_mentioned(text)
      return failure("not_shareable") unless shareable_with?(strangers)

      save(text, share_with: strangers)
      ServiceResult.success(result: message)
    end

    def notify = NotifyAboutMessageService.new(message).call

    private

    attr_reader :user, :discussion, :message

    def save(text, share_with:)
      ApplicationRecord.transaction do
        discussion.participants << share_with
        @message = discussion.messages.create!(user:, text:)
        claim_attachments
      end
    end

    def newly_mentioned(text)
      return [] unless discussion.restricted? && discussion.authored_by?(user) && Mentionables.shareable?

      User.where(id: Message.mentioned_ids(text)).where.not(id: [user.id, *discussion.participant_ids]).to_a
    end

    def shareable_with?(users)
      users.empty? || (users.map(&:id) - Mentionables.for_existing(discussion, user:).where(id: users).ids).empty?
    end

    def claim_attachments
      Attachment
        .where(id: Attachments::ClaimableIdsFromText.call(message.text, user:))
        .find_each { it.update!(container: message) }
    end

    def failure(error) = ServiceResult.failure(message: I18n.t("planner.errors.#{error}"))
  end
end
