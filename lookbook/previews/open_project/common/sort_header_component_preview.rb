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

module OpenProject
  module Common
    # @logical_path OpenProject/Common
    class SortHeaderComponentPreview < ViewComponent::Preview
      # Sortable headers render a link as their root element. The header the table
      # is currently sorted by shows the sort direction. Headers without a `href`
      # cannot be sorted and render a plain `div`.
      # @label Default
      def default
        render_with_template(
          template: "open_project/common/sort_header_component_preview/table",
          locals: {
            headers: [
              SortHeaderComponent.new(caption: "Name", href: "#", order: :asc),
              SortHeaderComponent.new(caption: "Status", href: "#"),
              SortHeaderComponent.new(caption: "Created on", href: "#"),
              SortHeaderComponent.new(caption: "Description")
            ]
          }
        )
      end

      # Content passed as a block replaces the caption and the sort indicator,
      # for example an action menu or an icon.
      # @label With custom content
      def with_custom_content
        render_with_template(template: "open_project/common/sort_header_component_preview/with_custom_content")
      end

      # @label Playground
      # @param caption [String]
      # @param sortable [Boolean]
      # @param order [Symbol] select [none, asc, desc]
      # @param highlight_on_hover [Boolean]
      def playground(caption: "Name", sortable: true, order: :none, highlight_on_hover: true)
        render_with_template(
          template: "open_project/common/sort_header_component_preview/table",
          locals: {
            headers: [
              SortHeaderComponent.new(caption:,
                                      href: sortable ? "#" : nil,
                                      order: order.to_sym == :none ? nil : order,
                                      highlight_on_hover:)
            ]
          }
        )
      end
    end
  end
end
