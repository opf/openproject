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
  class RemoteClient
    API_PATH = "/api/v3/status_reporting"

    def initialize(connection:, user:)
      @connection = connection
      @user = user
    end

    def post_report(payload)
      post("#{API_PATH}/reports", payload)
    end

    def provision_project(payload)
      post("#{API_PATH}/projects", payload)
    end

    def check
      @connection.connected?(@user) ? authenticated_check : anonymous_check
    end

    def get(path, token: nil)
      response = session(token).get(@connection.endpoint(path))
      interpret_response(response)
    end

    private

    def anonymous_check
      capability = check_capability
      return ServiceResult.success(result: :api_requires_authorization) if capability.result == :authorization_needed
      return capability if capability.failure?

      ServiceResult.success(result: :authorization_needed)
    end

    def authenticated_check
      token = access_token
      return failure(:invalid_authorization) if token.failure?

      capability = check_capability(token: token.value!)
      return failure(:invalid_authorization) if capability.result == :authorization_needed
      return capability if capability.failure?

      check_identity(token.value!)
    end

    def check_identity(token)
      identity = get("/api/v3/users/me", token:)
      return failure(:invalid_authorization) if identity.failure? || identity.result["id"].blank?

      ServiceResult.success(result: :connected)
    end

    def check_capability(token: nil)
      response = get(API_PATH, token:)
      return response if response.failure?
      return response if response.result.values_at("format", "formatVersion") == %w[openreport 0.1]

      failure(:unsupported_format)
    end

    def post(path, payload)
      token = access_token
      return failure(:authorization_needed) if token.failure?

      client = session(token.value!)
      endpoint = @connection.endpoint(path)
      response = if payload.is_a?(String)
                   client.post(endpoint, headers: { "Content-Type" => "application/json" }, body: payload)
                 else
                   client.post(endpoint, json: payload)
                 end
      interpret_response(response)
    end

    def access_token
      OAuthClients::TokenFetcher.new(user: @user).access_token_for(oauth_client: @connection.oauth_client)
    end

    def session(token)
      client = OpenProject.httpx.with(headers: { "Accept" => "application/json" })
      token.present? ? client.with(headers: { "Authorization" => "Bearer #{token}" }) : client
    end

    def interpret_response(response)
      case response
      in status: 200..299
        body = response.json
        body.is_a?(Hash) ? ServiceResult.success(result: body) : failure(:invalid_response)
      in status: 401
        failure(:authorization_needed)
      in status: 403
        failure(:missing_permission)
      in status: 400..499
        rejected(response)
      else
        failure(:unavailable)
      end
    rescue JSON::ParserError
      failure(:invalid_response)
    end

    def rejected(response)
      result = failure(:rejected, status: response.status)
      body = response.json
      return result unless body.is_a?(Hash)

      error_messages(body).first(10).each do |message|
        result.errors.add(:base, message.truncate(500)) if message.is_a?(String)
      end

      result
    rescue JSON::ParserError
      result
    end

    def error_messages(body)
      embedded = body["_embedded"]
      return [body["message"]] unless embedded.is_a?(Hash)

      errors = Array.wrap(embedded["errors"]).filter_map { |error| error["message"] if error.is_a?(Hash) }
      errors.presence || [body["message"]]
    end

    def failure(key, **)
      result = ServiceResult.failure(result: key)
      result.errors.add(:base, I18n.t("status_reporting.connections.errors.#{key}", **))
      result
    end
  end
end
