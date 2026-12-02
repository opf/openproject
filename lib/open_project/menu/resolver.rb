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
    # Resolves the registered items of a menu into {OpenProject::Menu::Entry} values for one user and project.
    class Resolver
      def initialize(menu: nil, project: nil, user: nil, nodes: nil)
        @menu = menu
        @project = project
        @user = user
        @root_nodes = nodes
      end

      def entries(href:)
        entries_for(root_nodes, href)
      end

      def nodes
        entries_for(root_nodes, nil, shallow: true).map(&:node)
      end

      def allowed?(node)
        return false unless condition_met?(node)
        return true unless project

        return true if action_allowed?(node)

        node.allow_deeplink? ? node.children.any? { action_allowed?(it) } : false
      end

      def visible?(node)
        return true if hidden_menu_items.blank?

        (hidden_menu_items[menu.to_s] || []).exclude?(node.name.to_s)
      end

      private

      attr_reader :menu, :project, :user

      def action_allowed?(node)
        return true if node.skip_permissions_check?
        return false if user.nil?

        url = node.url(project)
        return true unless url

        begin
          user.allowed_based_on_permission_context?(url, project:)
        rescue Authorization::UnknownPermissionError, Authorization::IllegalPermissionContextError
          false
        end
      end

      def root_nodes
        @root_nodes ||= Redmine::MenuManager.items(menu, project).root.children
      end

      def entries_for(nodes, href, shallow: false)
        nodes
          .select { candidate?(it) }
          .filter_map { entry_for(it, href, shallow:) }
      end

      def candidate?(node)
        condition_met?(node) && visible?(node)
      end

      def condition_met?(node)
        node.condition.nil? || node.condition.call(project)
      end

      def entry_for(node, href, shallow: false)
        allowed_self = project.nil? || action_allowed?(node)
        return unless allowed_self || deeplink_candidate?(node)

        children = allowed_self && shallow ? [] : entries_for(node.children, href) + child_menu_entries(node, href)
        target = allowed_self ? node : deeplink_target(children)
        return if target.nil?

        build_entry(node:, target:, children:, href:)
      end

      def build_entry(node:, target:, children:, href:)
        Entry.new(
          node:,
          target:,
          href: (href.call(target) if href && linked?(node)),
          children:,
          descendant_names: children.flat_map { [it.name, *it.descendant_names] }
        )
      end

      def linked?(node)
        !node.partial && !node.heading?
      end

      def deeplink_candidate?(node)
        node.allow_deeplink? && !node.partial
      end

      def deeplink_target(children)
        children.find { !it.partial? }&.target
      end

      def child_menu_entries(node, href)
        return [] if node.child_menus.nil?

        items = child_menu_items(node)
        return [] if user.nil?

        items
          .select { candidate?(it) }
          .select { user.allowed_in_project?(it.url(project), project) }
          .map { build_entry(node: it, target: it, children: [], href:) }
      end

      def child_menu_items(node)
        items = node.child_menus.call(project)
        unless items.is_a?(Array) && items.all?(Redmine::MenuManager::MenuItem)
          raise Redmine::MenuManager::MenuError, ":child_menus must be an array of MenuItems"
        end

        items
      end

      def hidden_menu_items
        @hidden_menu_items ||= OpenProject::Configuration.hidden_menu_items
      end
    end
  end
end
