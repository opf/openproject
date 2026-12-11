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
  module Menu
    # Turns an {OpenProject::Menu::Entry} into the arguments of a Primer list item, the same way for
    # every list type (NavList, ActionList, ActionMenu). Grouping, dividers and selection stay with
    # the menu that renders the list.
    class ItemPresentation
      include AccessibilityHelper
      include OpPrimer::AttributesHelper

      EXTERNAL_LINK_ICON = "link-external"

      def initialize(entry, project: nil)
        @entry = entry
        @project = project
      end

      def arguments
        {
          href: entry.href,
          icon: node.icon(project),
          label:,
          content_arguments:,
          **item_html_arguments
        }
      end

      def add_trailing_visual(item)
        item.with_trailing_visual_icon(icon: node.icon_after) if node.icon_after.present?
      end

      private

      attr_reader :entry, :project

      delegate :node, to: :entry

      def label
        OpenProject::Common::MenuItemLabelComponent.new(
          caption: node.caption(project),
          lang: menu_item_locale(node),
          enterprise: node.enterprise_feature_missing?,
          badge: node.badge(project:)
        )
      end

      def item_html_arguments
        node.html_options.slice(:id, :classes).compact_blank
      end

      def content_arguments
        html = node.html_options
        external = external_link_arguments
        data = merge_data({ data: html[:data] }, external)

        {
          **html.except(:id, :classes, :class, :data),
          **external,
          classes: html[:class],
          data:
        }
      end

      def external_link_arguments
        return {} unless node.icon_after.to_s == EXTERNAL_LINK_ICON

        { target: "_blank", data: { allow_external_link: true } }
      end
    end
  end
end
