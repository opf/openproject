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
    # Turns an {OpenProject::Menu::Entry} into the arguments and visuals of a Primer list item,
    # the same way for every list type (NavList, ActionList, ActionMenu). Grouping, dividers
    # and selection stay with the menu that renders the list.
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
          label: node.caption(project),
          href: entry.href,
          label_arguments: { lang: menu_item_locale(node) },
          content_arguments:,
          **registered_id
        }
      end

      def add_visuals(item)
        add_leading_visual(item)
        add_trailing_visual(item)
      end

      private

      attr_reader :entry, :project

      delegate :node, to: :entry

      def registered_id
        id = node.html_options[:id]
        id.present? ? { id: } : {}
      end

      def content_arguments
        html = node.html_options
        external = external_link_arguments
        data = merge_data({ data: html[:data] }, external)

        {
          **html.except(:id, :class, :data),
          **external,
          classes: html[:class],
          data:
        }
      end

      def external_link_arguments
        return {} unless node.icon_after == EXTERNAL_LINK_ICON

        { target: "_blank", data: { allow_external_link: true } }
      end

      def add_leading_visual(item)
        icon = node.icon(project)
        item.with_leading_visual_icon(icon:) if icon.present?
      end

      def add_trailing_visual(item)
        if node.enterprise_feature_missing?
          item.with_trailing_visual_icon(
            icon: :"op-enterprise-addons",
            classes: "upsell-colored",
            aria: { label: I18n.t(:label_enterprise_edition) }
          )
        elsif node.icon_after.present?
          item.with_trailing_visual_icon(icon: node.icon_after)
        elsif (badge = node.badge(project:)).present?
          item.with_trailing_visual_label(scheme: :accent) { I18n.t(badge) }
        end
      end
    end
  end
end
