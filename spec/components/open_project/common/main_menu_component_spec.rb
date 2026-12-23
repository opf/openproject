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

require "rails_helper"

RSpec.describe OpenProject::Common::MainMenuComponent, type: :component do
  def menu_item(name, url = "/#{name}", **options)
    Redmine::MenuManager::MenuItem.new(name, url, options)
  end

  let(:root_node) { menu_item(:root, nil) }
  let(:current_menu_item) { nil }
  let(:entries) do
    OpenProject::Menu::Resolver
      .new(menu: :test_menu, nodes: root_node.children)
      .entries(href: ->(node) { node.url(nil) })
  end

  before do
    resolver = ActionView::FixtureResolver.new("test/_menu.html.erb" => "<p><%= name %>/<%= parent_name %></p>")
    vc_test_controller.prepend_view_path(resolver)
  end

  subject(:rendered_component) do
    render_inline(described_class.new(entries:, project: nil, current_menu_item:))
    page
  end

  def labeled_list(name, visible: true)
    return have_selector(:role, "group", accessible_name: name, class: "op-sidebar-nav-list") if visible == true

    have_element(:div, class: "op-sidebar-nav-list", visible:) do |list|
      heading = list.find(:element, :h2, class: "sr-only", visible: :all)
      heading.text(:all) == name && list["role"] == "group" && list["aria-labelledby"] == heading[:id]
    end
  end

  def root_list(visible: true)
    labeled_list("Side Menu", visible:)
  end

  def panel(caption, visible: true)
    have_element(:section, visible:) do |section|
      heading = section.find(:element, :h2, id: section["aria-labelledby"], visible: :all)
      heading.text(:all).strip == caption
    end
  end

  context "with a parent whose children are visible" do
    before do
      root_node << (menu_item(:parent_node, caption: "Parent node").tap do |parent|
        parent << menu_item(:child_one, caption: "Child one")
        parent << menu_item(:child_two, caption: "Child two")
        parent << menu_item(:child_three, caption: "Child three")
      end)
    end

    it "renders the parent in the root list with a descend button" do
      expect(rendered_component).to root_list
      within_root = rendered_component.find(:element, :div, "data-menus--main-target": "root")
      expect(within_root).to have_link("Parent node", href: "/parent_node")
      expect(within_root).to have_button(accessible_name: "Open Parent node sub-menu")
    end

    it "renders the children in a hidden panel" do
      expect(rendered_component).to have_element(
        :section, "data-menus--main-target": "panel", "data-name": "parent_node", visible: :hidden
      )
      expect(rendered_component).to panel("Parent node", visible: :hidden)
      %w[Child\ one Child\ two Child\ three].each do |caption|
        expect(rendered_component).to have_link(caption, href: "/#{caption.parameterize.underscore}", visible: :hidden)
      end
    end
  end

  context "with a parent whose children are all invisible" do
    before do
      root_node << (menu_item(:parent_node, caption: "Parent node").tap do |parent|
        parent << menu_item(:child_one, if: proc { false })
        parent << menu_item(:child_two, if: proc { false })
      end)
    end

    it "renders the parent as a single item without a panel" do
      expect(rendered_component).to have_link("Parent node", href: "/parent_node")
      expect(rendered_component).to have_no_button(accessible_name: "Open Parent node sub-menu")
      expect(rendered_component).to have_no_element(:section, visible: :all)
    end
  end

  context "with a badge" do
    before { root_node << menu_item(:testing, caption: "This is a test", badge: "label_me") }

    it "renders the badge as a label" do
      expect(rendered_component).to have_link("This is a test", href: "/testing")
      expect(rendered_component).to have_primer_label("me", scheme: :accent)
    end
  end

  context "with a registered grandchild as the current item" do
    let(:current_menu_item) { :grandchild }

    before do
      root_node << (menu_item(:parent_node, caption: "Parent node").tap do |parent|
        parent << menu_item(:child, caption: "Child").tap { it << menu_item(:grandchild, caption: "Grandchild") }
        parent << menu_item(:sibling, caption: "Sibling")
      end)
      root_node << menu_item(:other, caption: "Other").tap { it << menu_item(:other_child, caption: "Other child") }
    end

    it "opens the ancestor panel only" do
      expect(rendered_component).to root_list(visible: :hidden)
      expect(rendered_component).to panel("Parent node")
      expect(rendered_component).to panel("Other", visible: :hidden)
      expect(rendered_component).to have_css(".op-sidebar-nav-list", count: 1)
    end

    it "marks the panel child containing it as current" do
      expect(rendered_component).to have_link("Child", href: "/child", current: "page")
      expect(rendered_component).to have_no_link("Grandchild", visible: :all)
    end
  end

  context "with a hidden menu item",
          with_config: { "hidden_menu_items" => { "test_menu" => ["hidden_child", "hidden_top"] } } do
    before do
      root_node << menu_item(:hidden_top, caption: "Hidden top")
      root_node << (menu_item(:parent_node, caption: "Parent node").tap do |parent|
        parent << menu_item(:hidden_child, caption: "Hidden child")
        parent << menu_item(:shown_child, caption: "Shown child")
      end)
    end

    it "omits it from the root list and the panel" do
      expect(rendered_component).to have_no_link("Hidden top", visible: :all)
      expect(rendered_component).to have_no_link("Hidden child", visible: :all)
      expect(rendered_component).to have_link("Shown child", visible: :hidden)
    end

    context "when it is the current item" do
      let(:current_menu_item) { :hidden_child }

      it "keeps the root list open and all panels closed" do
        expect(rendered_component).to root_list
        expect(rendered_component).to panel("Parent node", visible: :hidden)
      end
    end
  end

  context "with a current grandchild under a hidden child",
          with_config: { "hidden_menu_items" => { "test_menu" => ["hidden_child"] } } do
    let(:current_menu_item) { :grandchild }

    before do
      root_node << (menu_item(:parent_node, caption: "Parent node").tap do |parent|
        parent << menu_item(:hidden_child).tap { it << menu_item(:grandchild) }
        parent << menu_item(:shown_child, caption: "Shown child")
      end)
    end

    it "keeps the root list open and all panels closed" do
      expect(rendered_component).to root_list
      expect(rendered_component).to panel("Parent node", visible: :hidden)
    end
  end

  context "with a wiki item selected through the no-menu-item prefix" do
    let(:current_menu_item) { :"no-menu-item-wiki-foo" }

    before { root_node << menu_item(:"wiki-foo", caption: "Foo wiki") }

    it "marks the wiki item as current" do
      expect(rendered_component).to have_link("Foo wiki", href: "/wiki-foo", current: "page")
    end

    context "when the wiki item has a partial child" do
      before { root_node.children.first << menu_item(:wiki_menu_partial, partial: "test/menu") }

      it "opens its panel" do
        expect(rendered_component).to root_list(visible: :hidden)
        expect(rendered_component).to have_element(:section, "data-name": "wiki-foo")
        expect(rendered_component).to have_css("p", text: "wiki_menu_partial/wiki-foo")
      end
    end
  end

  context "with two parents" do
    before do
      root_node << menu_item(:first, caption: "First").tap { it << menu_item(:first_child, caption: "First child") }
      root_node << menu_item(:second, caption: "Second").tap { it << menu_item(:second_child, caption: "Second child") }
    end

    context "when the current item is a panel child" do
      let(:current_menu_item) { :second_child }

      it "opens that panel only" do
        expect(rendered_component).to root_list(visible: :hidden)
        expect(rendered_component).to panel("Second")
        expect(rendered_component).to panel("First", visible: :hidden)
        expect(rendered_component).to have_link("Second child", current: "page")
      end
    end

    context "when the current item is not in this menu" do
      let(:current_menu_item) { :elsewhere }

      it "keeps the root list open and all panels closed" do
        expect(rendered_component).to root_list
        expect(rendered_component).to panel("First", visible: :hidden)
        expect(rendered_component).to panel("Second", visible: :hidden)
      end
    end
  end

  context "when the current item is a parent with only a partial child" do
    let(:current_menu_item) { :work_packages }

    before do
      root_node << menu_item(:overview, caption: "Overview")
      root_node << (menu_item(:work_packages, caption: "Work packages").tap do |parent|
        parent << menu_item(:query_select, partial: "test/menu")
      end)
    end

    it "opens its panel" do
      expect(rendered_component).to root_list(visible: :hidden)
      expect(rendered_component).to have_element(:section, "data-name": "work_packages")
      expect(rendered_component).to have_css("p", text: "query_select/work_packages")
      expect(rendered_component)
        .to have_element(:button, "data-menus--main-name-param": "work_packages", visible: :hidden) { |button|
          button["data-action"] == "menus--main#descend"
        }
    end
  end

  context "with a partial-only top level" do
    before { root_node << menu_item(:notification_grouping_select, partial: "test/menu") }

    it "renders the partial" do
      expect(rendered_component).to have_css("p", text: "notification_grouping_select/root")
      expect(rendered_component).to have_no_css(".op-sidebar-nav-list", visible: :all)
    end
  end

  context "with a parent and a top-level partial" do
    before do
      root_node << menu_item(:parent_node, caption: "Parent node").tap { it << menu_item(:child, caption: "Child") }
      root_node << menu_item(:teaser, partial: "test/menu")
    end

    it "shows the partial with the root list while no panel is open" do
      expect(rendered_component).to root_list
      expect(rendered_component).to have_css("p", text: "teaser/root")
    end

    context "when a panel is open" do
      let(:current_menu_item) { :child }

      it "hides the partial with the root list" do
        expect(rendered_component).to panel("Parent node")
        expect(rendered_component).to have_element(:div, "data-menus--main-target": "root", visible: :hidden) do |root|
          root.has_css?(".op-sidebar-nav-list", visible: :all) && root.has_css?("p", text: "teaser/root", visible: :all)
        end
        expect(rendered_component).to have_css("p", text: "teaser/root", visible: :hidden)
      end
    end
  end

  context "without allowed items" do
    before { root_node << menu_item(:never, if: proc { false }) }

    it "renders nothing" do
      expect(rendered_component).to have_no_css("*", visible: :all)
    end
  end

  context "for landmarks" do
    let(:current_menu_item) { :child }

    before do
      root_node << menu_item(:parent_node, caption: "Parent node").tap { it << menu_item(:child, caption: "Child") }
    end

    it "labels each list by a heading and adds no landmark" do
      expect(rendered_component).to root_list(visible: :hidden)
      expect(rendered_component).to panel("Parent node")
      expect(rendered_component).to have_no_element(:nav, visible: :all)
      expect(rendered_component).to have_no_css("div[aria-label]", visible: :all)
    end
  end
end
