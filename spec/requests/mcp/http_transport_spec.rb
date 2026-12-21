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

RSpec.describe "MCP HTTP transport" do
  shared_let(:access_token) { create(:oauth_access_token, scopes: "mcp") }
  shared_let(:server_config) { create(:mcp_configuration, identifier: McpConfiguration::SERVER_CONFIGURATION_IDENTIFIER) }
  shared_let(:tool_config) { create(:mcp_configuration, identifier: McpTools::SearchProjects.qualified_name) }
  # The modern lifecycle requires `Mcp-Method` to mirror the request method on every POST, and the
  # SEP-2575 `_meta` envelope in the body (`modern_params` below).
  def modern_headers(method)
    { "MCP-Protocol-Version" => MCP::Configuration::LATEST_MODERN_PROTOCOL_VERSION, "Mcp-Method" => method }
  end

  def modern_params
    {
      _meta: {
        "io.modelcontextprotocol/protocolVersion" => MCP::Configuration::LATEST_MODERN_PROTOCOL_VERSION,
        "io.modelcontextprotocol/clientCapabilities" => {}
      }
    }
  end

  before do
    server_config.save!
    tool_config.save!
  end

  def post_mcp(body, headers: {})
    header "Authorization", "Bearer #{access_token.plaintext_token}"
    header "Content-Type", "application/json"
    header "Accept", "application/json, text/event-stream"
    headers.each { |name, value| header name, value }
    post "/mcp", body.to_json
  end

  describe "a notification" do
    before { post_mcp({ jsonrpc: "2.0", method: "notifications/initialized", params: {} }) }

    it "is acknowledged with 202 and no body" do
      expect(last_response).to have_http_status(202)
      expect(last_response.body).to be_empty
    end
  end

  describe "an unknown method" do
    it "responds 404 with the JSON-RPC method not found error to a 2026-07-28 client" do
      post_mcp({ jsonrpc: "2.0", id: 2, method: "not_exist", params: modern_params }, headers: modern_headers("not_exist"))

      expect(last_response).to have_http_status(404)
      expect(JSON.parse(last_response.body).dig("error", "code")).to eq(-32601)
    end

    it "keeps responding 200 to a client that does not claim the 2026-07-28 version" do
      post_mcp({ jsonrpc: "2.0", id: 2, method: "not_exist", params: {} })

      expect(last_response).to have_http_status(200)
      expect(JSON.parse(last_response.body).dig("error", "code")).to eq(-32601)
    end
  end

  describe "a successful request" do
    it "still responds 200 with the result" do
      post_mcp({ jsonrpc: "2.0", id: 3, method: "tools/list", params: modern_params }, headers: modern_headers("tools/list"))

      expect(last_response).to have_http_status(200)
      expect(JSON.parse(last_response.body).dig("result", "tools")).not_to be_empty
    end
  end

  describe "the initialize handshake" do
    it "negotiates a legacy protocol version and keeps serving requests without a session" do
      post_mcp({ jsonrpc: "2.0", id: 1, method: "initialize",
                 params: { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "test", version: "1.0" } } })

      expect(last_response).to have_http_status(200)
      result = JSON.parse(last_response.body).fetch("result")
      expect(result["protocolVersion"]).to eq("2025-06-18")
      expect(result["capabilities"]).to have_key("tools")

      post_mcp({ jsonrpc: "2.0", id: 2, method: "tools/list", params: {} })

      expect(last_response).to have_http_status(200)
      expect(JSON.parse(last_response.body).dig("result", "tools")).to be_present
    end
  end

  describe "exception reporting" do
    before do
      allow(OpenProject::Appsignal).to receive(:enabled?).and_return(true)
      allow(OpenProject::Appsignal).to receive(:trace_exception)
      allow(OpenProject::Appsignal).to receive(:increment_counter)
    end

    it "does not trace an error the client caused" do
      post_mcp({ jsonrpc: "2.0", id: 4, method: "tools/call", params: { name: "does_not_exist" } })

      expect(last_response).to have_http_status(200)
      expect(OpenProject::Appsignal).not_to have_received(:trace_exception)
      expect(OpenProject::Appsignal).to have_received(:increment_counter)
        .with("mcp.client_errors", 1, { type: "invalid_params" })
    end

    it "traces an error raised inside a tool" do
      allow(McpTools::SearchProjects).to receive(:new).and_raise(ActiveRecord::RecordNotFound)
      post_mcp({ jsonrpc: "2.0", id: 5, method: "tools/call", params: { name: "search_projects" } })

      expect(last_response).to have_http_status(200)
      expect(OpenProject::Appsignal).to have_received(:trace_exception)
        .with(an_instance_of(ActiveRecord::RecordNotFound), anything)
      expect(OpenProject::Appsignal).not_to have_received(:increment_counter)
    end
  end
end
