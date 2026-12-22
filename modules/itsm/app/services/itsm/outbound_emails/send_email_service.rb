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
      include Dry::Monads::Do.for(:steps)

      REJECTIONS = [Net::SMTPFatalError, Net::SMTPSyntaxError, Net::SMTPUnsupportedCommand].freeze
      RETRIED_ERRORS = %i[delivery_failed unreachable].freeze
      DELIVERY_ERRORS = [Net::SMTPError, OpenSSL::SSL::SSLError, SocketError, SystemCallError, IOError, Timeout::Error].freeze
      SMTP_ANSWER = /\A(?<reply>\d{3})[ -](?:(?<status>\d\.\d{1,3}\.\d{1,3})\b)?/

      protected

      def perform
        sent = sent_message
        return ServiceResult.success(result: sent) if sent

        steps.either(
          ->(message) { ServiceResult.success(result: message) },
          ->(error) { failed(error) }
        )
      rescue StandardError => e
        raise if transmitted

        failed(unexpected_error(e).failure)
      end

      private

      attr_reader :previous_error_code, :transmitted

      def thread = raise(SubclassResponsibilityError)

      def sent_message = raise(SubclassResponsibilityError)

      def unsent_message = raise(SubclassResponsibilityError)

      def build_email(_message, _mailbox, _addresses) = raise(SubclassResponsibilityError)

      def allowed = Success()

      def message_updated = nil

      def message = @message ||= unsent_message.tap { @previous_error_code = it.error_code }

      def steps
        yield allowed
        mailbox = yield outgoing_mailbox
        addresses = yield checked_addresses(mailbox.mail_server)
        yield queue_message(mailbox)
        email = yield transmit(mailbox, addresses)
        @transmitted = true
        sent(email)
      end

      def outgoing_mailbox
        mailbox = OutgoingMailbox.first_of(thread.work_package.project)
        mailbox ? Success(mailbox) : failure(:no_outgoing_mailbox)
      end

      def checked_addresses(mail_server)
        Adapters::CheckedAddresses.call(mail_server.host).or { |error| failure(error.code) }
      end

      def queue_message(mailbox)
        message.assign_attributes(message_attributes(mailbox))

        message.save ? Success(message) : failure(:invalid)
      end

      def message_attributes(mailbox)
        attributes = MessageAttributes.from_thread(thread, mailbox).to_h

        message.persisted? ? attributes.except(:message_id) : attributes
      end

      def transmit(mailbox, addresses)
        email = build_email(message, mailbox, addresses).deliver_now
        email.perform_deliveries ? Success(email) : failure(:not_delivered)
      rescue *REJECTIONS => e
        failure(rejection_code(e.message), e.message)
      rescue *DELIVERY_ERRORS => e
        failure(:delivery_failed, e.message)
      rescue StandardError => e
        unexpected_error(e)
      end

      # Enhanced status codes (RFC 3463) say more than the reply code, so they come first.
      def rejection_code(answer)
        reply, status = answer.match(SMTP_ANSWER)&.values_at(:reply, :status)

        case [status, reply]
        in [/\A\d\.1\./, _] | [nil, "550" | "553"] then :recipient_rejected
        in [/\A\d\.(2\.3|3\.4)\z/, _] | [nil, "552"] then :message_too_large
        in [/\A\d\.7\./, _] then :message_refused
        else :delivery_rejected
        end
      end

      def unexpected_error(error)
        OpenProject.logger.error("Email message #{message.id} failed (#{error.class.name})", exception: error)
        failure(:unexpected_error)
      end

      def sent(email)
        message.update!(status: :sent, to_addresses: Array(email.to), cc_addresses: Array(email.cc))
        message_updated
        Success(message)
      end

      def failed(error)
        return service_failure(error.code, result: thread) unless thread && message.persisted?

        message.update!(status: retried?(error.code) ? :queued : :failed, error_code: error.code, error_message: error.payload)
        message_updated
        service_failure(error.code, result: message)
      end

      def retried?(code) = params.fetch(:retry_later, false) && RETRIED_ERRORS.include?(code)

      def failure(code, error_message = nil) = Failure(SimpleError.new(source: self.class, code:, payload: error_message))
    end
  end
end
