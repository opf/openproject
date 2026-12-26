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
  # Notifies those mentioned in a message, and those who have taken part in the discussion before.
  class NotifyAboutMessageService
    def initialize(message)
      @message = message
      @discussion = message.discussion
    end

    def call
      mentioned = recipients(Message.mentioned_ids(message.text), setting: :mentioned)
      mentioned.each { |user| send_mail(user, notify(user, :mentioned)) }

      recipients(participant_ids - mentioned.map(&:id), setting: :watched).each { notify(it, :watched) }
    end

    private

    attr_reader :message, :discussion

    delegate :work_package, to: :discussion, private: true

    def participant_ids
      [discussion.user_id, *discussion.participant_ids, *discussion.messages.pluck(:user_id)].uniq
    end

    def recipients(ids, setting:)
      User
        .active
        .where(id: ids)
        .where.not(id: message.user_id)
        .select { |user| wants?(user, setting) && discussion.visible?(user) }
    end

    def wants?(user, setting)
      settings = user.notification_settings.where(project: [nil, work_package.project])
      (settings.find(&:project_id) || settings.first)&.public_send(setting)
    end

    def notify(recipient, reason)
      Notifications::CreateService
        .new(user: message.user)
        .call(recipient_id: recipient.id, resource: work_package, reason:, actor: message.user)
        .on_success { |call| MessageNotification.create!(message:, notification: call.result) }
        .result
    end

    def send_mail(recipient, notification)
      return unless recipient.pref.immediate_reminders[:mentioned]

      DiscussionMailer.mentioned(message, recipient).deliver_later
      notification.update_column(:mail_alert_sent, true)
    end
  end
end
