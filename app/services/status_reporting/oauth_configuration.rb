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
  class OAuthConfiguration
    attr_reader :connection

    def initialize(connection)
      @connection = connection
    end

    def token_endpoint
      connection.endpoint("/oauth/token")
    end

    def authorization_uri(state:, code_verifier:)
      challenge = Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier), padding: false)
      query = URI.encode_www_form(
        client_id: connection.client_id,
        redirect_uri: Connection.redirect_uri,
        response_type: "code",
        scope: "api_v3",
        state:,
        code_challenge: challenge,
        code_challenge_method: "S256"
      )

      "#{connection.endpoint('/oauth/authorize')}?#{query}"
    end
  end
end
