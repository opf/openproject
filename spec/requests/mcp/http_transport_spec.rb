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

  before { server_config.save! }

  def post_mcp(body)
    header "Authorization", "Bearer #{access_token.plaintext_token}"
    header "Content-Type", "application/json"
    post "/mcp", body.to_json
  end

  describe "a notification" do
    before { post_mcp({ jsonrpc: "2.0", method: "notifications/initialized", params: {} }) }

    it "is acknowledged with 202 and no body" do
      expect(last_response).to have_http_status(202)
      expect(last_response.body).to be_empty
    end
  end
end
