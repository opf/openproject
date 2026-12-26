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

require "spec_helper"

RSpec.describe "Status reporting connections", :skip_csrf, type: :rails_request do
  let(:attributes) do
    { name: "Receiving OpenProject", url: "https://target.example.com/openproject/", client_id: "client", client_secret: "secret" }
  end

  describe "administration" do
    current_user { create(:admin) }

    it "stores OAuth credentials for a target without persisting or displaying the secret in clear text" do
      post admin_status_reporting_connections_path, params: { status_reporting_connection: attributes }

      connection = StatusReporting::Connection.find_by!(name: attributes[:name])
      expect(response).to redirect_to(edit_admin_status_reporting_connection_path(connection))
      expect(connection.url).to eq("https://target.example.com/openproject")
      expect(connection.encrypted_client_secret).not_to eq("secret")
      expect(connection.oauth_client[:client_secret]).to be_nil
      expect(connection.oauth_client.client_secret).to eq("secret")

      follow_redirect!

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include('value="secret"')
      expect(response.body).to include("Health check")
    end

    it "records and renders the health check", :disable_ssrf_filter, :webmock do
      connection = StatusReporting::Connection.create!(attributes)
      stub_request(:get, "#{connection.url}/api/v3/status_reporting")
        .to_return_json(body: { format: "openreport", formatVersion: "0.1" })

      post check_admin_status_reporting_connection_path(connection)

      expect(response).to redirect_to(edit_admin_status_reporting_connection_path(connection))
      report = connection.health_reports.last
      expect(report).to be_warning

      follow_redirect!

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Connect your target account to complete the OAuth2 check.")
    end

    it "discards authorizations and health checks when the target changes" do
      connection = StatusReporting::Connection.create!(attributes)
      reporter = create(:user)
      connection.oauth_client.oauth_client_tokens.create!(user: reporter, access_token: "reporter-token")
      group = HealthReport::ResultGroup.new(key: :target, results: [HealthReport::Result.success(:api)])
      connection.health_reports.create!(results: [group])

      patch admin_status_reporting_connection_path(connection),
            params: { status_reporting_connection: { url: "https://new-target.example.com" } }

      expect(response).to redirect_to(edit_admin_status_reporting_connection_path(connection))
      expect(connection.reload.connected?(reporter)).to be(false)
      expect(connection.health_reports).to be_empty
      expect(connection.client_secret).to eq("secret")
    end

    it "lists the configured targets" do
      connection = StatusReporting::Connection.create!(attributes)

      get admin_status_reporting_connections_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(connection.name)
    end
  end

  describe "a non-administrator" do
    current_user { create(:user) }

    it "cannot register a target" do
      expect do
        post admin_status_reporting_connections_path, params: { status_reporting_connection: attributes }
      end.not_to change(StatusReporting::Connection, :count)

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "OAuth", :disable_ssrf_filter, :webmock do
    let(:reporter) { create(:user) }
    let(:connection) { StatusReporting::Connection.create!(attributes) }
    let(:base_url) { connection.url }
    let(:target_uri) { edit_admin_status_reporting_connection_path(connection) }

    current_user { reporter }

    it "connects the reporter's target identity with a state-bound PKCE exchange" do
      get connection.authorization_path(destination_url: target_uri)

      authorization_uri = URI.parse(response.location)
      query = URI.decode_www_form(authorization_uri.query).to_h
      expect(authorization_uri.path).to eq("/openproject/oauth/authorize")
      expect(query).to include("client_id" => "client", "code_challenge_method" => "S256", "scope" => "api_v3")

      token_request = stub_request(:post, "#{base_url}/oauth/token")
        .with { |request| valid_pkce_exchange?(request, query) }
        .to_return_json(body: { access_token: "reporter-token", token_type: "Bearer" })
      stub_request(:get, "#{base_url}/api/v3/users/me")
        .with(headers: { "Authorization" => "Bearer reporter-token" })
        .to_return_json(body: { id: 652 })

      get status_reporting_oauth_callback_path, params: { state: query.fetch("state"), code: "authorization-code" }

      expect(token_request).to have_been_requested.once
      expect(response).to redirect_to(target_uri)
      expect(connection.connected?(reporter)).to be(true)
      identity = connection.oauth_client.remote_identities.find_by!(user: reporter)
      expect(identity.origin_user_id.to_s).to eq("652")
    end

    it "rejects a callback without its matching state" do
      get connection.authorization_path(destination_url: target_uri)

      get status_reporting_oauth_callback_path, params: { state: "mismatched", code: "authorization-code" }

      expect(response).to redirect_to(root_path)
      expect(connection.connected?(reporter)).to be(false)
    end

    def valid_pkce_exchange?(request, query)
      form = URI.decode_www_form(request.body).to_h
      verifier = form.fetch("code_verifier")
      challenge = Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false)

      form.fetch("grant_type") == "authorization_code" &&
        form.fetch("redirect_uri") == query.fetch("redirect_uri") &&
        challenge == query.fetch("code_challenge")
    end
  end
end
