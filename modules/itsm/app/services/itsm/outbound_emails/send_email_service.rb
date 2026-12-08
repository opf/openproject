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
    class SendEmailService < BaseService
      include Dry::Monads::Result(SimpleError)
      include Dry::Monads::Do.for(:send_email)

      REJECTIONS = [Net::SMTPFatalError, Net::SMTPSyntaxError, Net::SMTPUnsupportedCommand].freeze
      RETRIED_ERRORS = %i[delivery_failed unreachable].freeze
      DELIVERY_ERRORS = [Net::SMTPError, OpenSSL::SSL::SSLError, SocketError, SystemCallError, IOError, Timeout::Error].freeze

      protected

      def perform
        message = sent_message
        return ServiceResult.success(result: message) if message

        send_email.either(
          ->(sent) { ServiceResult.success(result: sent) },
          ->(error) { failed_result(error) }
        )
      end

      private

      def thread = raise(SubclassResponsibilityError)

      def sent_message = raise(SubclassResponsibilityError)

      def unsent_message = raise(SubclassResponsibilityError)

      def build_email(_message, _mailbox, _addresses) = raise(SubclassResponsibilityError)

      def allowed = Success()

      def send_email
        yield allowed
        mailbox = yield outgoing_mailbox
        return queue_message(mailbox) if params[:queue_only]

        addresses = yield checked_addresses(mailbox.mail_server)
        message = yield queue_message(mailbox)
        deliver(message, mailbox, addresses)
      end

      def outgoing_mailbox
        mailbox = OutgoingMailbox.first_of(thread.work_package.project)
        mailbox ? Success(mailbox) : failure(:no_outgoing_mailbox)
      end

      def checked_addresses(mail_server)
        Adapters::CheckedAddresses.call(mail_server.host).or { |error| failure(error.code) }
      end

      def queue_message(mailbox)
        message = unsent_message
        message.assign_attributes(message_attributes(message, mailbox))

        message.save ? Success(message) : failure(:invalid, record: message)
      end

      def message_attributes(message, mailbox)
        attributes = MessageAttributes.from_thread(thread, mailbox).to_h

        message.persisted? ? attributes.except(:message_id) : attributes
      end

      def deliver(message, mailbox, addresses)
        send_mail(message, mailbox, addresses)
          .either(->(email) { sent(message, email) }, ->(error) { not_sent(message, error.code, error.payload) })
      end

      def send_mail(message, mailbox, addresses)
        email = deliver_now(message, mailbox, addresses)
        email.perform_deliveries ? Success(email) : delivery_error(:not_delivered)
      rescue *REJECTIONS => e
        delivery_error(:delivery_rejected, e.message)
      rescue *DELIVERY_ERRORS => e
        delivery_error(:delivery_failed, e.message)
      rescue StandardError => e
        OpenProject.logger.error("Email message #{message.id} failed (#{e.class.name})", exception: e)
        delivery_error(:unexpected_error, e.class.name)
      end

      def deliver_now(message, mailbox, addresses) = build_email(message, mailbox, addresses).deliver_now

      def delivery_error(code, error_message = nil) = Failure(SimpleError.new(source: self.class, code:, payload: error_message))

      def sent(message, email)
        message.update!(status: :sent, to_addresses: Array(email.to), cc_addresses: Array(email.cc))
        Success(message)
      end

      def not_sent(message, code, error_message)
        message.update!(status: retried?(code) ? :queued : :failed, error_message:)
        failure(code, record: message)
      end

      def failed_result(error)
        message = unsent_message
        if message.persisted? && message.queued? && !retried?(error.code)
          message.update!(status: :failed, error_message: error.code.to_s)
        end

        service_failure(error.code, result: error.payload)
      end

      def retried?(code) = params[:retry_later] && RETRIED_ERRORS.include?(code)

      def failure(code, record: thread) = Failure(SimpleError.new(source: self.class, code:, payload: record))
    end
  end
end
