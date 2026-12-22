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
      FAILURE_REASONS = {
        "recipient_rejected" => :recipient_rejected,
        "message_too_large" => :message_too_large,
        "not_available" => :not_available,
        "not_delivered" => :not_delivered,
        "delivery_rejected" => :unexpected,
        "invalid" => :unexpected,
        "unexpected_error" => :unexpected
      }.freeze
      UNRESENDABLE_ERRORS = %w[recipient_rejected message_too_large].freeze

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

        status, error_code = reply_statuses(journal.journable_id)[journal.id]
        return never_queued(journal.journable_id) unless status

        delivery_of(status, error_code)
      end

      def comment_details(journal, user:)
        return unless ITSM.helpdesk_available?

        to_addresses, cc_addresses, requester_email, requester_name = reply_recipients(journal.journable_id)[journal.id]
        return unless to_addresses && user.allowed_in_work_package?(:add_work_package_comments, journal.journable)

        RecipientsComponent.new(to_addresses:, cc_addresses:, requester_email:, requester_name:)
      end

      def composer_details(work_package:)
        thread = EmailThread.find_by(work_package:)
        return unless thread

        RecipientsComponent.new(to_addresses: [thread.requester_email], cc_addresses: thread.recipients,
                                requester_email: thread.requester_email, requester_name: thread.requester_name)
      end

      def recorded_delivery(cause) = delivery_of(cause["status"], cause["error_code"])

      def redeliverable?(journal, user:)
        return false unless ITSM.helpdesk_available?

        status, error_code = reply_statuses(journal.journable_id)[journal.id]

        [nil, "failed"].include?(status) && UNRESENDABLE_ERRORS.exclude?(error_code) &&
          available?(work_package: journal.journable, user:)
      end

      def redeliver(journal, user:)
        RequestStore.delete(reply_statuses_key(journal.journable_id))

        Journal.transaction do
          journal.lock!
          next ServiceResult.failure if EmailMessage.replies_to(journal).where.not(status: :failed).exists?

          queue(journal, sender: user)
        end
      end

      def delivery_changed_journal_ids(work_package:, since:)
        return [] unless ITSM.helpdesk_available?

        replies(work_package.id).updated_after(since).pluck(:journal_id)
      end

      private

      # In one transaction, as an email without a job would stay queued forever.
      def queue(journal, sender:)
        EmailMessage.transaction do
          QueueReplyService.new.call(journal:).on_success { SendReplyJob.perform_later(journal, sender.id) }
        end
      end

      def delivery_of(status = nil, error_code = nil)
        case status
        in "queued" then delivery_in(:pending, :clock, (reason(:retrying) if error_code))
        in "sent" then delivery_in(:delivered, icon)
        in "failed" then delivery_in(:failed, :alert, (reason(FAILURE_REASONS.fetch(error_code, :mailbox)) if error_code))
        in nil then nil
        end
      end

      # Without the email thread, its emails were erased and there is nothing left to report.
      def never_queued(work_package_id)
        delivery_in(:failed, :alert, reason(:unexpected)) if email_thread?(work_package_id)
      end

      def email_thread?(work_package_id)
        RequestStore.fetch(:"itsm_email_thread_#{work_package_id}") { EmailThread.exists?(work_package_id:) }
      end

      def delivery_in(state, icon, reason = nil)
        WorkPackages::CommentDelivery.new(state:, icon:, reason:, label: I18n.t("itsm.reply_audience.delivery.#{state}"))
      end

      def reason(key) = I18n.t(key, scope: "itsm.reply_audience.delivery.reasons")

      def reply_statuses(work_package_id)
        RequestStore.fetch(reply_statuses_key(work_package_id)) do
          replies(work_package_id).pluck(:journal_id, :status, :error_code).to_h { |id, *rest| [id, rest] }
        end
      end

      def reply_statuses_key(work_package_id) = :"itsm_reply_statuses_#{work_package_id}"

      def reply_recipients(work_package_id)
        RequestStore.fetch(:"itsm_reply_recipients_#{work_package_id}") do
          replies(work_package_id)
            .pluck(:journal_id, :to_addresses, :cc_addresses, "itsm_email_threads.requester_email",
                   "itsm_email_threads.requester_name")
            .to_h { |id, *rest| [id, rest] }
        end
      end

      def replies(work_package_id) = EmailMessage.replies.of_work_package(work_package_id)
    end
  end
end
