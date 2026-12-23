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

require "net/smtp"

module ITSM
  module Adapters
    class SmtpProbe
      include Dry::Monads::Result(SimpleError)

      def initialize(mail_server:, address:)
        @mail_server = mail_server
        @address = address
      end

      def call
        Success(smtp.start(&:capable_auth_types))
      rescue Net::SMTPUnsupportedCommand
        failure(code: :starttls_not_offered)
      rescue Net::OpenTimeout, Net::ReadTimeout
        failure(code: :timeout)
      rescue OpenSSL::SSL::SSLError => e
        failure(code: :tls_failed, payload: e.message)
      rescue SocketError, SystemCallError, IOError => e
        failure(code: :unreachable, payload: e.message)
      rescue Net::SMTPError => e
        failure(code: :server_error, payload: e.message)
      end

      private

      attr_reader :mail_server, :address

      def smtp
        Net::SMTP.new(address,
                      mail_server.port,
                      tls: mail_server.tls?,
                      starttls: mail_server.starttls? && :always,
                      tls_hostname: mail_server.host,
                      ssl_context_params: { min_version: MailServer::MIN_TLS_VERSION }).tap do |smtp|
          smtp.open_timeout = MailServer::TIMEOUT
          smtp.read_timeout = MailServer::TIMEOUT
        end
      end

      def failure(code:, payload: nil)
        Failure(SimpleError.new(source: self.class, code:, payload:))
      end
    end
  end
end
