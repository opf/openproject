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

module ITSM
  module OutboundEmails
    class ReplyAudience < WorkPackages::CommentAudience
      def key = "email_reply"

      def label = I18n.t("itsm.reply_audience.label")

      def description = I18n.t("itsm.reply_audience.description")

      def icon = :"op-mail-sent"

      def highlight = :external

      def confirmation
        Confirmation.new(
          title: I18n.t("itsm.reply_audience.confirmation_title"),
          description: I18n.t("itsm.reply_audience.confirmation_description"),
          button_text: I18n.t("itsm.reply_audience.confirmation_button_text")
        )
      end

      def available?(work_package:, user:)
        ReplyAvailability.new(work_package:, user:).available?
      end

      def deliver(journal)
        QueueReplyService.new.call(journal:).on_success { SendReplyJob.perform_later(journal) }
      end

      def delivery(journal)
        return unless ITSM.helpdesk_available?

        status, error_message = reply_statuses(journal.journable_id)[journal.id]

        case status
        in "queued" then delivery_in(:pending, :clock, retrying_reason(error_message))
        in "sent" then delivery_in(:delivered, icon)
        in "failed" then delivery_in(:failed, :alert, ReplyFailure.reason(error_message))
        in nil then nil
        end
      end

      def delivery_changed_journal_ids(work_package:, since:)
        return [] unless ITSM.helpdesk_available?

        replies(work_package.id).updated_after(since).pluck(:journal_id)
      end

      private

      def delivery_in(state, icon, reason = nil)
        WorkPackages::CommentDelivery.new(state:, icon:, reason:, label: I18n.t("itsm.reply_audience.delivery.#{state}"))
      end

      def retrying_reason(error_message)
        I18n.t("itsm.reply_audience.delivery.reasons.retrying") if error_message.present?
      end

      def reply_statuses(work_package_id)
        RequestStore.fetch(:"itsm_reply_statuses_#{work_package_id}") do
          replies(work_package_id).pluck(:journal_id, :status, :error_message).to_h { |id, *rest| [id, rest] }
        end
      end

      def replies(work_package_id) = EmailMessage.replies.of_work_package(work_package_id)
    end
  end
end
