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
  class TableHeaderCellComponent < ApplicationComponent
    ORDERS = [nil, :asc, :desc].freeze
    ARIA_SORT = { asc: "ascending", desc: "descending" }.freeze

    attr_reader :caption

    def initialize(caption: nil, href: nil, order: nil, icon: nil, icon_only: !icon.nil?, padded: !icon_only,
                   link_arguments: {}, **th_arguments)
      super()

      @caption = caption
      @href = href
      @order = order&.to_sym
      @icon = icon
      @icon_only = icon_only
      @padded = padded
      @link_arguments = link_arguments
      @th_arguments = th_arguments

      raise ArgumentError, "order must be one of #{ORDERS.inspect}" unless ORDERS.include?(@order)
      raise ArgumentError, "link arguments need a href" if link_arguments.present? && href.nil?
    end

    def before_render
      raise ArgumentError, "a header with a href cannot wrap custom content" if @href && content?
      raise ArgumentError, "a header with an icon cannot wrap custom content" if @icon && content?
    end

    private

    attr_reader :href, :order, :icon

    # The caption is the header cell's explicit accessible name. Without it, the name is
    # derived from the cell's contents, which can include an action menu's trigger text and
    # is uppercased by the `text-transform` styling.
    def th_arguments
      { "aria-label": caption.presence, "aria-sort": ARIA_SORT[order] }
        .compact
        .merge(@th_arguments)
        .merge(class: class_names("table-header-cell", @th_arguments[:class]))
    end

    def link_arguments
      @link_arguments.merge(
        href:,
        class: class_names("table-header-cell--action",
                           { "table-header-cell--action_no-padding" => !@padded },
                           @link_arguments[:class])
      )
    end

    def content_class
      class_names("table-header-cell--content",
                  "table-header-cell--content_no-padding" => href || !@padded,
                  "table-header-cell--content_icon-only" => @icon_only)
    end
  end
end
