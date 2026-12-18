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

require "net/imap"

module ITSM
  module Adapters
    class ImapClient
      include Dry::Monads::Result(SimpleError)

      TLS_OPTIONS = { min_version: MailServer::MIN_TLS_VERSION }.freeze

      def initialize(mail_server:, timeout:, source:)
        @mail_server = mail_server
        @timeout = timeout
        @source = source
      end

      def connect(addresses)
        start_deadline

        open_connection(addresses).bind { mail_server.starttls? ? upgrade_to_tls : Success() }
      end

      def request(source: @source)
        Success(yield imap)
      rescue IO::TimeoutError
        failure(code: :timeout, source:)
      rescue OpenSSL::SSL::SSLError => e
        failure(code: :tls_failed, payload: e.message, source:)
      rescue SocketError, SystemCallError, IOError, Timeout::Error => e
        failure(code: :unreachable, payload: e.message, source:)
      rescue Net::IMAP::Error => e
        failure(code: :server_error, payload: e.message, source:)
      end

      def close
        deadline&.cancel
        log_out if imap && !imap.disconnected?
      end

      private

      attr_reader :mail_server, :timeout, :imap, :deadline

      def instance_variables_to_inspect = %i[@mail_server]

      def open_connection(addresses)
        request do
          @imap = ImapConnection.new(mail_server.host,
                                     addresses:,
                                     port: mail_server.port,
                                     ssl: mail_server.tls? && TLS_OPTIONS,
                                     open_timeout: MailServer::TIMEOUT)
        end
      end

      def upgrade_to_tls
        request { |imap| imap.capable?("STARTTLS") }.bind do |offered|
          next failure(code: :starttls_not_offered, source: @source) unless offered

          request { |imap| imap.starttls(**TLS_OPTIONS) }
        end
      end

      # Net::IMAP has no command timeout yet: https://github.com/ruby/net-imap/issues/278
      # Disconnecting from another thread makes the waiting command fail with an IOError.
      def start_deadline
        @deadline = Deadline.new(timeout) { imap&.disconnect }
      end

      def log_out
        logout = request(&:logout)
        request(&:disconnect)
        Rails.logger.warn { "IMAP logout failed (#{logout.failure.code})" } if logout.failure?
      end

      def failure(code:, source:, payload: nil)
        Failure(SimpleError.new(source:, code: deadline&.expired? ? :timeout : code, payload:))
      end
    end
  end
end
