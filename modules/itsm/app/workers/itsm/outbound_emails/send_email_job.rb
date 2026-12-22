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
    class SendEmailJob < ApplicationJob
      include GoodJob::ActiveJobExtensions::Concurrency

      class DeliveryFailed < StandardError; end

      ATTEMPTS = 10

      queue_with_priority :notification

      good_job_control_concurrency_with(
        perform_limit: 1,
        key: -> { "#{self.class.name}-#{arguments.first.id}" }
      )

      retry_on DeliveryFailed, wait: :polynomially_longer, attempts: ATTEMPTS do |job, _error|
        subject = job.log_subject(job.arguments.first)
        Rails.logger.warn { "#{job.email_name} for #{subject} not sent after #{job.executions} attempts" }
      end

      def perform(record, *details)
        Rails.logger.tagged("ITSM", log_subject(record)) do
          send_email(record, *details, retry_later: executions < ATTEMPTS).on_failure { not_sent(it) }
        end
      end

      def email_name = raise(SubclassResponsibilityError)

      def log_subject(_record) = raise(SubclassResponsibilityError)

      private

      def send_email(_record, *_details, retry_later:) = raise(SubclassResponsibilityError)

      def not_sent(result)
        codes = result.errors.symbols_for(:base)
        reason = ["#{email_name} not sent (#{codes.join(', ')})", server_message(result.result)].compact.join(": ")
        raise DeliveryFailed, reason if codes.any? { DeliveryErrors.of(it).retried }

        Rails.logger.warn { reason }
      end

      def server_message(record)
        record.error_message if record.is_a?(EmailMessage)
      end
    end
  end
end
