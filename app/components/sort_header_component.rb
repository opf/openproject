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

class SortHeaderComponent < ApplicationComponent
  ORDERS = [nil, :asc, :desc].freeze

  attr_reader :caption, :href, :order, :link_arguments, :th_arguments

  def initialize(caption: nil, href: nil, order: nil, icon_only: false, highlight_on_hover: true, outer_classes: nil,
                 link_arguments: {}, **th_arguments)
    super()

    @caption = caption
    @outer_classes = outer_classes
    @href = href
    @order = order&.to_sym
    @icon_only = icon_only
    @highlight_on_hover = highlight_on_hover
    @link_arguments = link_arguments
    @th_arguments = th_arguments

    raise ArgumentError, "order must be one of #{ORDERS.inspect}" unless ORDERS.include?(@order)
  end

  private

  def outer_tag
    href ? :a : :div
  end

  def outer_arguments
    classes = class_names("generic-table--sort-header-outer",
                          @outer_classes,
                          "generic-table--sort-header-outer_no-highlighting" => !@highlight_on_hover,
                          "generic-table--header_no-padding" => @icon_only)
    return { class: classes } unless href

    { class: classes, href:, rel: "nofollow", target: "_top", **link_arguments }
  end

  def inner_class
    class_names("generic-table--sort-header",
                "sort #{order}" => order,
                "generic-table--header_centered generic-table--header_no-min-width" => @icon_only)
  end

  def sort_indicator
    return unless order

    render Primer::Beta::Octicon.new(icon: :"sort-#{order}", size: :small, classes: "generic-table--sort-indicator")
  end
end
