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

module OpPrimer
  # @logical_path OpenProject/Primer
  class TableHeaderCellComponentPreview < ViewComponent::Preview
    # Sortable headers render a link that fills the header cell and highlights on hover.
    # The header the table is currently sorted by shows the sort direction. Headers
    # without a `href` cannot be sorted and render their caption without a link. An
    # `icon` is shown in front of the caption.
    # @label Default
    def default
      render_with_template(
        template: "op_primer/table_header_cell_component_preview/table",
        locals: {
          headers: [
            OpPrimer::TableHeaderCellComponent.new(caption: "Hierarchy", icon: :"op-hierarchy", href: "#"),
            OpPrimer::TableHeaderCellComponent.new(caption: "Name", href: "#", order: :asc),
            OpPrimer::TableHeaderCellComponent.new(caption: "Status", href: "#"),
            OpPrimer::TableHeaderCellComponent.new(caption: "Created on", href: "#"),
            OpPrimer::TableHeaderCellComponent.new(caption: "Description")
          ]
        }
      )
    end

    # Content passed as a block replaces the caption and the sort indicator, for
    # example an action menu. An interactive element in the content with the
    # `table-header-cell--action` class fills the header and highlights on hover.
    # @label With custom content
    def with_custom_content
      render_with_template(template: "op_primer/table_header_cell_component_preview/with_custom_content")
    end

    # @label Playground
    # @param caption [String]
    # @param sortable [Boolean]
    # @param order [Symbol] select [none, asc, desc]
    # @param icon [Symbol] select [none, op-hierarchy, star-fill]
    def playground(caption: "Name", sortable: true, order: :none, icon: :none)
      render_with_template(
        template: "op_primer/table_header_cell_component_preview/table",
        locals: {
          headers: [
            OpPrimer::TableHeaderCellComponent.new(caption:,
                                                   href: sortable ? "#" : nil,
                                                   order: order.to_sym == :none ? nil : order,
                                                   icon: icon.to_sym == :none ? nil : icon.to_sym)
          ]
        }
      )
    end
  end
end
