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
    module MainMenu
      class NavListComponent < ApplicationComponent
        include AccessibilityHelper
        include OpPrimer::AttributesHelper

        def initialize(entries:, project:, selected_item_id:, heading:, descend_names: [], **system_arguments)
          super()
          @entries = entries.reject(&:partial?)
          @project = project
          @descend_names = descend_names
          @selected_item_id = selected_item_id
          @nav_list = SidebarNavList.build(heading:, **system_arguments)
        end

        def render?
          @entries.any?
        end

        def before_render
          @entries.each { add_item(it) }
        end

        def call
          render(@nav_list)
        end

        private

        attr_reader :project

        def add_item(entry)
          node = entry.node
          @nav_list.with_item(**item_arguments(entry)) do |item|
            add_leading_visual(item, node)
            add_trailing_visual(item, node)
            add_descend_action(item, node) if @descend_names.include?(node.name)
          end
        end

        def item_arguments(entry)
          node = entry.node

          {
            label: node.caption(project),
            href: entry.href,
            selected_by_ids: SidebarNavList.selected_by_ids(entry.selected_by?(@selected_item_id)),
            label_arguments: { lang: menu_item_locale(node) },
            content_arguments: content_arguments(node),
            data: { name: node.name },
            **registered_id(node)
          }
        end

        def registered_id(node)
          id = node.html_options[:id]
          id.present? ? { id: } : {}
        end

        def content_arguments(node)
          html = node.html_options
          external = external_link_arguments(node)
          data = merge_data({ data: html[:data] }, external)

          {
            **html.except(:id, :class, :data),
            **external,
            classes: html[:class],
            data:
          }
        end

        def external_link_arguments(node)
          return {} unless node.icon_after == "link-external"

          { target: "_blank", data: { allow_external_link: true } }
        end

        def add_leading_visual(item, node)
          icon = node.icon(project)
          item.with_leading_visual_icon(icon:) if icon.present?
        end

        def add_trailing_visual(item, node)
          if node.enterprise_feature_missing?
            item.with_trailing_visual_icon(icon: :"op-enterprise-addons", classes: "upsell-colored")
          elsif node.icon_after.present?
            item.with_trailing_visual_icon(icon: node.icon_after)
          elsif (badge = node.badge(project:)).present?
            item.with_trailing_visual_label(scheme: :accent) { I18n.t(badge) }
          end
        end

        def add_descend_action(item, node)
          item.with_trailing_action(
            icon: :"arrow-right",
            tooltip_direction: :se,
            aria: { label: I18n.t(:label_go_forward, module: node.html_options[:title] || node.caption(project)) },
            data: { action: "menus--main#descend", menus__main_name_param: node.name }
          )
        end
      end
    end
  end
end
