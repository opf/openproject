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

module Redmine::MenuManager::MenuHelper
  include ::Redmine::MenuManager::MenuNodeRules
  include ::Redmine::MenuManager::TopMenuHelper
  include ::Redmine::MenuManager::WikiMenuHelper
  include AccessibilityHelper
  include IconsHelper

  delegate :current_menu_item, to: :controller

  def render_main_menu(menu, project = nil)
    menu = :project_menu if menu.nil? && project&.persisted?
    return if menu.blank? || menu == :none

    build_wiki_menus(project) if menu == :project_menu && project&.persisted?

    render(
      OpenProject::Common::MainMenuComponent.new(
        entries: menu_entries(menu, project),
        project:,
        current_menu_item:
      )
    )
  end

  def menu_entries(menu, project = nil)
    OpenProject::Menu::Resolver
      .new(menu:, project:, user: User.current)
      .entries(href: ->(node) { node_url(node, project) })
  end

  def allowed_node_url(node, project)
    user = User.current
    if !(node_action_allowed? node, project, user) && node.allow_deeplink?
      allowed_child = node.children.find { |child| node_action_allowed? child, project, user }
      if allowed_child
        node_url allowed_child, project
      end
    else
      node_url node, project
    end
  end

  private

  def node_url(node, project)
    engine = node_engine(node)
    url = node.url(project)

    case url
    when NilClass
      "#"
    when Hash
      engine.url_for((project.nil? ? url : { node.param => project }.merge(url)).merge(only_path: true))
    when Array
      components = url.dup
      options = components.extract_options!
      engine.polymorphic_path(components, options)
    when Symbol
      engine.respond_to?(url) ? engine.send(url) : engine.polymorphic_path(url)
    else
      engine.url_for(url)
    end
  end

  def node_engine(node)
    node.engine ? send(node.engine) : main_app
  end
end
