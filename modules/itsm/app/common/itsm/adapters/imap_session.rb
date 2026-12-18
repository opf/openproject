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
  module Adapters
    class ImapSession
      include Dry::Monads::Result(SimpleError)

      SESSION_TIMEOUT = 5.minutes
      FOLDER = "INBOX"

      def self.open(mail_server:, auth_strategy:)
        session = new(mail_server:, auth_strategy:)
        session.connect.bind { yield session }
      ensure
        session&.close
      end

      def initialize(mail_server:, auth_strategy:)
        @mail_server = mail_server
        @auth_strategy = auth_strategy
      end

      def connect
        close
        @client = new_client

        checked_addresses
          .bind { |addresses| client.connect(addresses) }
          .bind { log_in }
          .bind { client.request { |imap| imap.select(FOLDER) } }
          .fmap { self }
      end

      def request(source:, &)
        client.request(source:, &)
      end

      def close
        client&.close
      end

      private

      attr_reader :mail_server, :auth_strategy, :client

      def instance_variables_to_inspect = %i[@mail_server]

      def checked_addresses = CheckedAddresses.call(mail_server.host)

      def new_client
        ImapClient.new(mail_server:, timeout: SESSION_TIMEOUT, source: self.class)
      end

      def log_in
        # The strategy returns its own Result, which request wraps once more.
        client.request { |imap| auth_strategy.call(imap) }.flatten
      end
    end
  end
end
