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
    module Validators
      class MailServerConnectionValidator < HealthReports::ValidatorGroup
        OAUTH_MECHANISMS = %w[XOAUTH2 OAUTHBEARER].freeze

        private

        def validate
          register_checks(:name_resolved, :address_allowed, :port_reachable, :tls_established, :password_login_offered)

          name_resolved
          address_allowed
          port_reachable
          encryption_established
          password_login_offered
        end

        def probe(_address)
          raise SubclassResponsibilityError
        end

        def password_login_offered?(_capabilities)
          raise SubclassResponsibilityError
        end

        def oauth_offered?(_capabilities)
          raise SubclassResponsibilityError
        end

        def name_resolved
          @addresses = OpenProject::SsrfProtection.resolver.call(subject.host)

          fail_check(:name_resolved, :name_not_resolved, context: { host: subject.host }) if @addresses.empty?
          pass_check(:name_resolved)
        end

        def address_allowed
          blocked = @addresses.find { |address| !OpenProject::SsrfProtection.safe_ip?(address) }

          fail_check(:address_allowed, :address_not_allowed, context: { address: blocked.to_s }) if blocked
          pass_check(:address_allowed)
        end

        def port_reachable
          @address = @addresses.map(&:to_s).find { |address| reachable?(address) }

          fail_check(:port_reachable, @connection_error, context: { port: subject.port }) if @address.nil?
          pass_check(:port_reachable)
        end

        def reachable?(address)
          Socket.tcp(address, subject.port, connect_timeout: MailServer::TIMEOUT) { true }
        rescue Errno::ETIMEDOUT, IO::TimeoutError
          @connection_error = :connection_timeout
          false
        rescue SystemCallError, SocketError
          @connection_error = :connection_failed
          false
        end

        def encryption_established
          @capabilities = probe(@address).call.value_or do |error|
            fail_check(:tls_established, error.code, context: { message: error.payload })
          end

          pass_check(:tls_established)
        end

        def password_login_offered
          if password_login_offered?(@capabilities)
            pass_check(:password_login_offered)
          elsif oauth_offered?(@capabilities)
            fail_check(:password_login_offered, :oauth_only)
          else
            fail_check(:password_login_offered, :password_login_not_offered)
          end
        end
      end
    end
  end
end
