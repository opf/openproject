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

      # Must be stateless, because OpenProject runs puma so sessions would not survive a worker switch. If we ever want
      # server-side notifications to just re-use the MCP gem, that'll need to be changed.
      #
      # n.b.: (timfel) dns_rebinding_protection is off, because this endpoint only accepts OAuth bearer tokens, which
      # browsers do not attach on their own. If we ever want cookie auth we should turn it on with `allowed_hosts:` on
      # the instance configuration.
      transport = MCP::Server::Transports::StreamableHTTPTransport.new(
        server,
        stateless: true,
        serve_subscriptions_listen: false,
        dns_rebinding_protection: false
      )

      response_status, response_headers, response_body = transport.call(env)

      status response_status
      response_headers.each { |name, value| header name, value }
      # 'binary' format stops Grape from JSON-serializing the transport's already-serialized body
      env["api.format"] = :binary
      Array(response_body).join
    end
  end
end
