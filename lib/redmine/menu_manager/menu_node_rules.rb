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

module Redmine::MenuManager::MenuNodeRules
  def allowed_node?(node, user, project)
    OpenProject::Menu::Resolver.new(project:, user:).allowed?(node)
  end

  def visible_node?(menu, node)
    OpenProject::Menu::Resolver.new(menu:).visible?(node)
  end

  def has_allowed_children?(node, project, user = User.current)
    node.has_children? && node.children.any? { allowed_node?(it, user, project) }
  end

  def first_level_menu_items_for(menu, project = nil, user = User.current, &)
    OpenProject::Menu::Resolver.new(menu:, project:, user:).nodes.tap do |items|
      items.each(&) if block_given?
    end
  end

  private

  def menu_items_for(enumerable, menu, project = nil, user = User.current)
    enumerable.select do |node|
      next if node.name == :root

      allowed_node?(node, user, project) && visible_node?(menu, node)
    end
  end

  def node_action_allowed?(node, project, user)
    OpenProject::Menu::Resolver.new(project:, user:).action_allowed?(node)
  end
end
