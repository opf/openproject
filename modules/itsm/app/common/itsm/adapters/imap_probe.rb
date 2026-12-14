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
    class ImapProbe
      include Dry::Monads::Result(SimpleError)

      TIMEOUT = 20.seconds

      def initialize(mail_server:, address:)
        @mail_server = mail_server
        @address = address
      end

      def call
        # Net::IMAP has no command timeout yet: https://github.com/ruby/net-imap/issues/278
        @deadline = Deadline.new(TIMEOUT) { imap&.disconnect }

        connect
          .bind { upgrade_to_tls }
          .bind { imap_request { imap.capabilities } }
      ensure
        deadline&.cancel
        disconnect
      end

      private

      attr_reader :mail_server, :address, :imap, :deadline

      def connect
        imap_request do
          @imap = ImapConnection.new(mail_server.host,
                                     addresses: [address],
                                     port: mail_server.port,
                                     ssl: mail_server.tls? && ImapSession::TLS_OPTIONS,
                                     open_timeout: MailServer::TIMEOUT)
        end
      end

      def upgrade_to_tls
        return Success() unless mail_server.starttls?

        imap_request { imap.capable?("STARTTLS") }.bind do |offered|
          next failure(code: :starttls_not_offered) unless offered

          imap_request { imap.starttls(**ImapSession::TLS_OPTIONS) }
        end
      end

      def disconnect
        return if imap.nil? || imap.disconnected?

        imap_request { imap.logout }
        imap_request { imap.disconnect }
      end

      def imap_request
        Success(yield)
      rescue IO::TimeoutError
        failure(code: :timeout)
      rescue OpenSSL::SSL::SSLError => e
        failure(code: :tls_failed, payload: e.message)
      rescue SocketError, SystemCallError, IOError, Timeout::Error => e
        failure(code: :unreachable, payload: e.message)
      rescue Net::IMAP::Error => e
        failure(code: :server_error, payload: e.message)
      end

      def failure(code:, payload: nil)
        Failure(SimpleError.new(source: self.class, code: deadline&.expired? ? :timeout : code, payload:))
      end
    end
  end
end
