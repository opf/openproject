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

module McpTools
  class SearchPortfolios < SearchTool
    default_title "Search portfolios"
    default_description "Search portfolios matching all of the passed input parameters. " \
                        "Parameters not passed are ignored. Results are limited to a maximum " \
                        "of #{page_size} portfolios. To get the rest of the results, call the tool again with a" \
                        "page number of 2 or higher."

    name "search_portfolios"
    annotations read_only: true, idempotent: true, destructive: false
    enable_pagination

    filter :name, filter_class: "Queries::Projects::Filters::NameFilter", operator: "~"
    filter :identifier
    filter :status_code

    input_schema(
      additionalProperties: false,
      properties: {
        name: { type: "string", description: "Name of the portfolio. Accepts partial names, not case-sensitive." },
        identifier: {
          type: %w[string array],
          items: { type: "string" },
          description: "Portfolio identifier. Case-sensitive, matching exactly. Pass a list to match several identifiers."
        },
        status_code: { type: "string", enum: Project.status_codes.keys, description: "The portfolio status." }
      }
    )

    def base_scope
      Success(Project.portfolio.visible)
    end

    def format_item(item)
      API::V3::Projects::ProjectRepresenter.create(item, current_user:)
    end
  end
end
