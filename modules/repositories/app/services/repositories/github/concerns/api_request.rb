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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Repositories::Github::Concerns
  module APIRequest
    API_HEADERS = {
      "Accept" => "application/vnd.github+json",
      "X-GitHub-Api-Version" => "2022-11-28"
    }.freeze

    private

    def httpx
      http = OpenProject.httpx.with(headers: API_HEADERS)
      provider.api_token.present? ? http.bearer_auth(provider.api_token) : http
    end

    def api_url(path)
      base = provider.url == "https://github.com" ? "https://api.github.com" : "#{provider.url.chomp('/')}/api/v3"
      "#{base}/#{path.delete_prefix('/')}"
    end

    def handle_response(response, &)
      return failure(code: :connection_error, payload: response.error) if response.is_a?(HTTPX::ErrorResponse)

      case response
      in { status: 200..299 }
        parse_json(response, &)
      in { status: 401 }
        failure(code: :unauthorized, payload: response.body.to_s)
      in { status: 404 }
        failure(code: :not_found, payload: response.body.to_s)
      else
        failure(code: :request_failed, payload: "HTTP #{response.status}: #{response.body}")
      end
    end

    def parse_json(response)
      json = response.json
    rescue HTTPX::Error, MultiJSON::ParseError
      failure(code: :invalid_response, payload: response.body.to_s)
    else
      yield json
    end
  end
end
