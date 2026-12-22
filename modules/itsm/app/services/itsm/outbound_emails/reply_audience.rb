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

      def editable? = false

      def deliver(journal) = queue(journal, sender: journal.user)

      def delivery(journal)
        return unless ITSM.helpdesk_available?

        replies = replies_to(journal)
        # Without the email thread, its emails were erased and there is nothing left to report.
        return unless replies.thread

        email = replies.email_of(journal)
        email ? delivery_of(email.status, email.error_code) : delivery_of("failed", "unexpected_error")
      end

      def comment_details(journal, user:)
        return unless ITSM.helpdesk_available?

        replies = replies_to(journal)
        email = replies.email_of(journal)
        return unless email && user.allowed_in_work_package?(:add_work_package_comments, journal.journable)

        recipients(replies.thread, to_addresses: email.to_addresses, cc_addresses: email.cc_addresses)
      end

      def composer_details(work_package:)
        thread = WorkPackageReplies.of(work_package.id).thread
        return unless thread

        recipients(thread, to_addresses: [thread.requester_email], cc_addresses: thread.recipients)
      end

      def recorded_delivery(cause) = delivery_of(cause["status"], cause["error_code"])

      def redeliverable?(journal, user:)
        return false unless ITSM.helpdesk_available?

        resendable?(replies_to(journal).email_of(journal)) && available?(work_package: journal.journable, user:)
      end

      def redeliver(journal, user:)
        WorkPackageReplies.forget(journal.journable_id)

        Journal.transaction do
          journal.lock!
          next ServiceResult.failure if EmailMessage.replies_to(journal).where.not(status: :failed).exists?

          queue(journal, sender: user)
        end
      end

      def delivery_changed_journal_ids(work_package:, since:)
        return [] unless ITSM.helpdesk_available?

        EmailMessage.replies.of_work_package(work_package.id).updated_after(since).pluck(:journal_id)
      end

      private

      # In one transaction, as an email without a job would stay queued forever.
      def queue(journal, sender:)
        EmailMessage.transaction do
          QueueReplyService.new.call(journal:).on_success { SendReplyJob.perform_later(journal, sender.id) }
        end
      end

      def replies_to(journal) = WorkPackageReplies.of(journal.journable_id)

      def recipients(thread, to_addresses:, cc_addresses:)
        RecipientsComponent.new(to_addresses:, cc_addresses:,
                                requester_email: thread.requester_email, requester_name: thread.requester_name)
      end

      def resendable?(email)
        return true if email.nil?

        email.failed? && (email.error_code.nil? || DeliveryErrors.of(email.error_code).resendable)
      end

      def delivery_of(status, error_code)
        case status
        in "queued" then delivery_in(:pending, :clock, (reason(:retrying) if error_code))
        in "sent" then delivery_in(:delivered, icon)
        in "failed" then delivery_in(:failed, :alert, (reason(DeliveryErrors.of(error_code).reason) if error_code))
        end
      end

      def delivery_in(state, icon, reason = nil)
        WorkPackages::CommentDelivery.new(state:, icon:, reason:, label: I18n.t("itsm.reply_audience.delivery.#{state}"))
      end

      def reason(key) = I18n.t(key, scope: "itsm.reply_audience.delivery.reasons")
    end
  end
end
