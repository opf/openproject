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
  class OAuthConnectionsController < ApplicationController
    before_action :require_login

    no_authorization_required! :authorize, :callback

    def authorize
      connection = Connection.find(params.expect(:id))
      state = SecureRandom.urlsafe_base64(32)
      code_verifier = SecureRandom.urlsafe_base64(48)
      store_authorization(connection, state:, code_verifier:)

      redirect_to connection.oauth_configuration.authorization_uri(state:, code_verifier:), allow_other_host: true
    end

    def callback
      context = session.delete(:status_reporting_oauth)
      return authorization_failed(root_path) unless valid_state?(context)

      connection = Connection.find_by(id: context.fetch("connection_id"))
      return authorization_failed(destination(context)) unless connection

      finish_authorization(connection, context)
    end

    private

    def store_authorization(connection, state:, code_verifier:)
      session[:status_reporting_oauth] = {
        "state" => state,
        "code_verifier" => code_verifier,
        "destination_url" => safe_destination_url,
        "connection_id" => connection.id,
        "configuration" => connection.authorization_fingerprint,
        "user_id" => current_user.id,
        "expires_at" => 10.minutes.from_now.to_i
      }
    end

    def safe_destination_url
      url = params[:destination_url].to_s
      return url if url.match?(%r{\A/(?!/)[^[:cntrl:]\\]*\z})

      root_path
    end

    def valid_state?(context)
      return false unless context && context.fetch("user_id") == current_user.id
      return false if context.fetch("expires_at") < Time.current.to_i

      state = params[:state]
      state.is_a?(String) && ActiveSupport::SecurityUtils.secure_compare(context.fetch("state"), state)
    end

    def destination(context)
      context.fetch("destination_url")
    end

    def finish_authorization(connection, context)
      code = params[:code]
      location = destination(context)
      return authorization_failed(location) unless code.is_a?(String) && code.present?

      service = AuthorizeConnectionService.new(connection:, user: current_user)
      result = service.call(code:, code_verifier: context.fetch("code_verifier"), configuration: context.fetch("configuration"))
      return authorization_failed(location) if result.failure?

      redirect_to location, notice: t("status_reporting.connections.authorized")
    end

    def authorization_failed(path)
      redirect_to path, alert: t("status_reporting.connections.authorization_failed")
    end
  end
end
