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

module Repositories::Github
  class HookHandler
    KNOWN_EVENTS = %w[
      check_run
      issue_comment
      ping
      pull_request
    ].freeze

    def process(_hook, request, params, user)
      event_type = request.env["HTTP_X_GITHUB_EVENT"]

      Rails.logger.debug { "Received github webhook #{event_type} (#{request.env['HTTP_X_GITHUB_DELIVERY']})" }

      return 404 unless KNOWN_EVENTS.include?(event_type)

      repository_url = params.dig(:payload, :repository, :html_url)
      # Pings of organization webhooks carry no repository to identify the provider by.
      return 200 if event_type == "ping" && repository_url.nil?

      provider = ::Repositories::GithubProvider.for_web_url(repository_url)
      return 404 if provider.nil?
      return 403 unless authorized?(request, user, provider)

      notify(params, user, provider, event_type) unless event_type == "ping"
      200
    end

    private

    def authorized?(request, user, provider)
      valid_signature?(request, provider) &&
        user.present? &&
        (provider.webhook_user_id.blank? || user.id == provider.webhook_user_id)
    end

    def notify(params, user, provider, event_type)
      payload = params[:payload]
                .permit!
                .to_h
                .merge("open_project_user_id" => user.id, "repository_provider_id" => provider.id)

      OpenProject::Notifications.send(:"github.#{event_type}", payload)
    end

    def valid_signature?(request, provider)
      secret = provider.webhook_secret.presence
      return true if secret.blank?

      signature_header = request.env["HTTP_X_HUB_SIGNATURE_256"]
      return false if signature_header.blank?

      expected = "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', secret, request.raw_post)}"
      ActiveSupport::SecurityUtils.secure_compare(expected, signature_header)
    end
  end
end
