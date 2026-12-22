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
    class SendReplyService < SendEmailService
      private

      def journal = params[:journal]

      def thread
        return @thread if defined?(@thread)

        @thread = EmailThread.find_by(work_package_id: journal.journable_id)
      end

      def sent_message = thread&.sent_reply(journal)

      def unsent_message = thread.unsent_reply(journal)

      def build_email(message, mailbox, addresses) = HelpdeskMailer.reply(message, mailbox, addresses)

      def message_updated
        return unless journaled_delivery?

        OpenProject::Mutex.with_advisory_lock_transaction(journal.journable) do
          Journal::NotificationConfiguration.with(false) do
            Journals::CreateService.new(journal.journable, User.system).call(cause: delivery_cause, skip_aggregation: true)
          end
        end
      rescue StandardError => e
        OpenProject.logger.error("Adding the delivery of comment #{journal.id} to the activity failed", exception: e)
      end

      def journaled_delivery?
        case message.status
        in "queued" then previous_error_code.nil?
        in "failed" then true
        in "sent" then problem_recorded?
        end
      end

      def problem_recorded?
        recorded = { type: Journal::CausedByCommentDelivery::TYPE, journal_id: journal.id }

        journal.journable.journals.exists?(["cause @> ?", recorded.to_json])
      end

      def delivery_cause
        Journal::CausedByCommentDelivery.new(
          audience: ReplyAudience.new.key,
          journal_id: journal.id,
          status: message.status,
          error_code: (message.error_code unless message.sent?)
        )
      end

      def allowed
        sender = User.find_by(id: params.fetch(:sender_id))
        available = sender && ReplyAvailability.new(work_package: journal.journable, user: sender).available?

        available ? Success() : failure(:not_available)
      end
    end
  end
end
