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

RSpec.describe StatusReporting::RemoteClient, :disable_ssrf_filter, :webmock do
  let(:connection) do
    StatusReporting::Connection.create!(
      name: "Target",
      url: "https://target.example.com",
      client_id: "client",
      client_secret: "secret"
    )
  end
  let(:user) { create(:user) }
  let(:client) { described_class.new(connection:, user:) }

  it "distinguishes API compatibility from personal authorization" do
    stub_request(:get, "#{connection.url}/api/v3/status_reporting")
      .to_return_json(body: { format: "openreport", formatVersion: "0.1" })

    expect(client.check.result).to eq(:authorization_needed)
  end

  it "recognizes a reachable target that requires authentication for the capability request" do
    stub_request(:get, "#{connection.url}/api/v3/status_reporting").to_return(status: 401)

    expect(client.check.result).to eq(:api_requires_authorization)
  end

  it "checks the authenticated target identity when connected" do
    connection.oauth_client.oauth_client_tokens.create!(user:, access_token: "token")
    stub_request(:get, "#{connection.url}/api/v3/status_reporting")
      .to_return_json(body: { format: "openreport", formatVersion: "0.1" })
    stub_request(:get, "#{connection.url}/api/v3/users/me")
      .with(headers: { "Authorization" => "Bearer token" })
      .to_return_json(body: { id: 652 })

    expect(client.check.result).to eq(:connected)
  end

  it "sends the archived JSON without changing its bytes" do
    connection.oauth_client.oauth_client_tokens.create!(user:, access_token: "token")
    snapshot = JSON.pretty_generate(format: "openreport", report: { revision: 1 })
    request = stub_request(:post, "#{connection.url}/api/v3/status_reporting/reports")
      .with { |received| received.headers["Content-Type"] == "application/json" && received.body == snapshot }
      .to_return_json(body: { workPackageId: 17 })

    expect(client.post_report(snapshot)).to be_success
    expect(request).to have_been_requested.once
  end

  it "reports missing definitions from the target without treating the request as successful" do
    connection.oauth_client.oauth_client_tokens.create!(user:, access_token: "token")
    stub_request(:post, "#{connection.url}/api/v3/status_reporting/projects")
      .with(headers: { "Authorization" => "Bearer token" }, body: { project: { identifier: "target" } }.to_json)
      .to_return_json(status: 422, body: { _embedded: { errors: [{ message: "Missing custom field: Theme" }] } })

    result = client.provision_project(project: { identifier: "target" })

    expect(result).to be_failure
    expect(result.errors.full_messages).to include("Missing custom field: Theme")
  end
end
