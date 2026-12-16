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

module StatusReporting
  class AuthorizeConnectionService
    def initialize(connection:, user:)
      @connection = connection
      @user = user
    end

    def call(code:, code_verifier:, configuration:)
      return ServiceResult.failure unless @connection.authorization_fingerprint == configuration

      token = token_request.authorization_code(code, redirect_uri: Connection.redirect_uri, code_verifier:)
      return ServiceResult.failure if token.failure?

      remote_id = target_account_id(token.value!)
      return ServiceResult.failure if remote_id.blank?

      store_current_authorization(token.value!, remote_id, configuration)
    rescue ActiveRecord::RecordInvalid, JSON::ParserError
      ServiceResult.failure
    end

    private

    def token_request
      OAuthClients::TokenRequest.new(
        token_endpoint: @connection.oauth_configuration.token_endpoint,
        client_id: @connection.client_id,
        client_secret: @connection.client_secret
      )
    end

    def target_account_id(data)
      return unless data.is_a?(Hash) && data["access_token"].is_a?(String) && data["access_token"].present?

      identity = RemoteClient.new(connection: @connection, user: @user).get("/api/v3/users/me", token: data["access_token"])
      identity.result["id"] if identity.success?
    end

    def store_current_authorization(data, remote_id, configuration)
      @connection.with_lock do
        return ServiceResult.failure unless @connection.authorization_fingerprint == configuration

        store_authorization(data, remote_id)
      end
    end

    def store_authorization(data, remote_id)
      client = @connection.oauth_client
      token = client.oauth_client_tokens.find_or_initialize_by(user: @user)
      token.update!(data.slice("access_token", "refresh_token", "expires_in", "token_type", "scope"))

      identity = client.remote_identities.find_or_initialize_by(user: @user, integration: @connection)
      identity.update!(origin_user_id: remote_id)

      ServiceResult.success(result: token)
    end
  end
end
