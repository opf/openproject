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

RSpec.describe OpenProject::Common::MainMenu::PanelComponent, type: :component do
  def menu_item(name, url = "/#{name}", **options)
    Redmine::MenuManager::MenuItem.new(name, url, options)
  end

  def entry(node, target: node, children: [])
    OpenProject::Menu::Entry.new(node:, target:, href: "/#{target.name}", children:, descendant_names: [])
  end

  let(:grandchild) { entry(menu_item(:grandchild, caption: "Grandchild")) }
  let(:list_child) { entry(menu_item(:list, caption: "List child"), children: [grandchild]) }
  let(:partial_child) { entry(menu_item(:custom, partial: "test/menu")) }
  let(:children) { [list_child, partial_child] }
  let(:parent) do
    menu_item(:gantt, caption: "Gantt charts", html: { data: { turbo: false }, id: "main-menu-gantt", accesskey: "g" })
  end
  let(:parent_entry) { entry(parent, target: menu_item(:gantt_target), children:) }
  let(:selected_item_id) { nil }
  let(:system_arguments) { { data: { menus__main_target: "panel", name: "gantt" } } }

  before do
    resolver = ActionView::FixtureResolver.new(
      "test/_menu.html.erb" => "<%# locals: (name:, parent_name:) %><p><%= name %>/<%= parent_name %></p>"
    )
    vc_test_controller.prepend_view_path(resolver)
  end

  subject(:rendered_component) do
    render_inline(
      described_class.new(entry: parent_entry, project: nil, selected_item_id:, **system_arguments)
    )
    page
  end

  it "renders a section passing system arguments through, grouped under the parent caption heading" do
    expect(rendered_component).to have_css("section[data-menus--main-target=panel][data-name=gantt]")
    expect(rendered_component).to have_selector(:role, "group", accessible_name: "Gantt charts") do |group|
      group.tag_name == "section"
    end
    expect(rendered_component).to have_no_css("section[aria-label]")
  end

  context "when a tag is passed" do
    let(:system_arguments) { { tag: :div, data: { name: "gantt" } } }

    it "still renders a section" do
      expect(rendered_component).to have_css("section[data-name=gantt]")
    end
  end

  context "when hidden" do
    let(:system_arguments) { { data: { menus__main_target: "panel", name: "gantt" }, hidden: true } }

    it "passes hidden to the section" do
      expect(rendered_component).to have_css("section[data-name=gantt][hidden]", visible: :hidden)
    end
  end

  it "renders a back button wired to ascend" do
    expect(rendered_component).to have_button(accessible_name: "Go back one menu level") do |button|
      button["data-action"] == "menus--main#ascend" &&
        button["data-menus--main-name-param"] == "gantt" &&
        button["data-tour-selector"] == "main-menu--arrow-left_gantt"
    end
  end

  it "links the parent to the entry target from within a heading" do
    expect(rendered_component).to have_heading("Gantt charts", level: 2) do |heading|
      heading.has_link?("Gantt charts", href: "/gantt_target")
    end
  end

  it "links the parent to the entry target with registered data but without id or accesskey" do
    link = rendered_component.find_link("Gantt charts", href: "/gantt_target")
    expect(link["data-turbo"]).to eq "false"
    expect(link["id"]).to be_nil
    expect(link["accesskey"]).to be_nil
  end

  context "with an English-only caption in another locale" do
    around { |example| I18n.with_locale(:de) { example.run } }

    it "marks the parent link as English" do
      expect(rendered_component).to have_link("Gantt charts", href: "/gantt_target") { |link| link["lang"] == "en" }
    end
  end

  it "renders link children in a group without repeating the parent caption" do
    expect(rendered_component).to have_selector(:role, "group", accessible_name: "Submenu", class: "op-sidebar-nav-list")
    expect(rendered_component).to have_heading("Gantt charts", count: 1)
    expect(rendered_component).to have_no_element(:nav, visible: :all)
    expect(rendered_component).to have_no_css("section[aria-label], div[aria-label]", visible: :all)
    expect(rendered_component).to have_link("List child", href: "/list")
  end

  it "renders partial children with name and parent_name locals" do
    expect(rendered_component).to have_css("p", text: "custom/gantt")
  end

  it "does not render grandchildren" do
    expect(rendered_component).to have_no_link("Grandchild", visible: :all)
  end
end
