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

module API
  class Mcp < ::API::RootAPI
    include ::API::AppsignalAPI

    default_format :json

    error_representer ::API::Mcp::ErrorRepresenter, "application/json; charset=utf-8"
    authentication_scope OpenProject::Authentication::Scope::MCP_SCOPE

    helpers do
      def server_config
        @server_config ||= McpConfiguration.server_config
      end

      # The MCP lifecycle declared in protocol version from 2026-07-28 should answer an unimplemented method with 404
      # and the `-32601` body as JSON-RPC. Clients can tell from the latter whether they are looking at a legacy server
      # that has no MCP endpoint at all or if they tried to call an unimplemented MCP method. Clients expecting an older
      # MCP protocol version keep getting their JSON-RPC errors with HTTP 200.
      #
      # n.b.: (timfel) This reads the protocol version the client expects from the header only, we won't see clients
      # that claim different versions in the header and the `_meta` field in the body, because then I don't know what to
      # tell them.
      def http_status_for(response)
        if MCP::Configuration.modern_protocol_version?(request.headers["MCP-Protocol-Version"])
           && response.dig("error", "code") == JsonRpcHandler::ErrorCode::METHOD_NOT_FOUND
          404
        else
          200
        end
      end
    end

    post "/" do
      unless server_config.enabled?
        status 404
        return "MCP server is not available."
      end

      server = MCP::Server.new(
        name: "openproject_mcp",
        title: server_config.title,
        # description: server_config.description, # not yet supported by mcp gem
        version: "1.0.0",
        tools: McpTools.enabled_mcp_tools,
        resources: McpResources.enabled_mcp_resources,
        resource_templates: McpResources.enabled_mcp_resource_templates,
        server_context: { current_user: User.current }
      )

      server.resources_read_handler { |params| McpResources.read_resource(params[:uri]) }

      response = server.handle_json(request.body.read)

      # Per spec a notification (which has no response) must be answered with 202. We've seen clients (Copilot Studio
      # and Codex in VS Code) refuse the handshake when the return code is anything but 202
      if response.nil?
        status 202
        # setting 'binary' as format stops Grape from sending the empty string through JSON serialization
        env["api.format"] = :binary
        return ""
      end

      # `handle_json` returns serialized JSON and Grape serializes whatever the endpoint returns, so parse the string
      # (also to derive the HTTP status from the body) and hand Grape a hash to serialize again. What a waste of CPU
      # cycles.
      parsed = JSON.parse(response)
      status http_status_for(parsed)
      parsed
    end
  end
end
