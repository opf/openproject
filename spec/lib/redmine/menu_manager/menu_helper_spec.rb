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

require "spec_helper"

RSpec.describe Redmine::MenuManager::MenuHelper, type: :helper do
  before do
    controller.define_singleton_method(:current_menu_item) { :index }

    # No permission for all unspecified URLs
    allow(Authorization).to receive(:permissions_for).and_return([])

    # Return a fake permission for the URLs that are allowed
    allowed_urls.each do |url|
      allow(Authorization).to receive(:permissions_for).with(url, any_args).and_return([fake_permission])
    end

    # When the permission is requested itself, return it
    allow(Authorization).to receive(:permissions_for).with(fake_permission).and_return([fake_permission])
    allow(Authorization).to receive(:permissions_for).with(:fake_permission).and_return([fake_permission])

    mock_permissions_for(current_user) do |mock|
      allowed_projects.each do |project|
        mock.allow_in_project :fake_permission, project:
      end
    end
  end

  let!(:fake_permission) do
    OpenProject::AccessControl::Permission.new(:fake_permission, { test: :index }, permissible_on: :project)
  end
  let(:allowed_urls) { [] }
  let(:allowed_projects) { [] }

  current_user { build_stubbed(:user) }

  describe "#render_main_menu" do
    subject(:rendered) { Capybara.string(helper.render_main_menu(menu, project)) }

    context "with a denied deeplinkable parent" do
      let(:menu) { :test_menu }
      let(:project) { build_stubbed(:project) }
      let(:allowed_projects) { [project] }
      let(:allowed_urls) { ["/first", "/second"] }
      let(:root_node) { Redmine::MenuManager::MenuItem.new(:root, nil, {}) }

      before do
        allow(Redmine::MenuManager).to receive(:items).with(:test_menu, project).and_return(root_node)

        parent = Redmine::MenuManager::MenuItem.new(:parent_node, "/denied", allow_deeplink: true)
        parent << Redmine::MenuManager::MenuItem.new(:first_child, "/first", {})
        parent << Redmine::MenuManager::MenuItem.new(:second_child, "/second", {})
        root_node << parent
      end

      context "when the first permitted child is hidden",
              with_config: { "hidden_menu_items" => { "test_menu" => ["first_child"] } } do
        it "links the parent to the first visible permitted child" do
          expect(rendered).to have_link("Parent node", href: "/second")
        end
      end

      context "when no child is visible",
              with_config: { "hidden_menu_items" => { "test_menu" => ["first_child", "second_child"] } } do
        it "renders nothing" do
          expect(rendered).to have_no_link("Parent node", visible: :all)
        end
      end
    end

    context "with a denied deeplinkable child whose first grandchild is hidden",
            with_config: { "hidden_menu_items" => { "test_menu" => ["first_grandchild"] } } do
      let(:menu) { :test_menu }
      let(:project) { build_stubbed(:project) }
      let(:allowed_projects) { [project] }
      let(:allowed_urls) { ["/first", "/second"] }
      let(:root_node) { Redmine::MenuManager::MenuItem.new(:root, nil, {}) }
      let(:second_grandchild_options) { {} }

      before do
        allow(Redmine::MenuManager).to receive(:items).with(:test_menu, project).and_return(root_node)

        parent = Redmine::MenuManager::MenuItem.new(:parent_node, "/denied", allow_deeplink: true)
        child = Redmine::MenuManager::MenuItem.new(:child_node, "/denied", allow_deeplink: true)
        child << Redmine::MenuManager::MenuItem.new(:first_grandchild, "/first", {})
        child << Redmine::MenuManager::MenuItem.new(:second_grandchild, "/second", second_grandchild_options)
        parent << child
        root_node << parent
      end

      it "links the parent and the child to the second grandchild" do
        expect(rendered).to have_link("Parent node", href: "/second")
        expect(rendered).to have_link("Child node", href: "/second", visible: :hidden)
      end

      context "when the second grandchild is unusable too" do
        let(:second_grandchild_options) { { if: proc { false } } }

        it "renders nothing" do
          expect(rendered).to have_no_link("Parent node", visible: :all)
        end
      end
    end

    context "for the my menu" do
      let(:menu) { :my_menu }
      let(:project) { nil }

      current_user { create(:user) }

      it "links to the account pages" do
        expect(rendered).to have_selector(:role, "group", accessible_name: "Side Menu", class: "op-sidebar-nav-list")
        expect(rendered).to have_link("Account", href: "/my/account")
        expect(rendered).to have_link("Language and region", href: "/my/locale")
      end
    end
  end

  describe "#menu_entries" do
    subject(:hrefs) { helper.menu_entries(:test_menu, project).map(&:href) }

    let(:project) { nil }
    let(:root_node) { Redmine::MenuManager::MenuItem.new(:root, nil, {}) }
    let(:nodes) { [] }

    def menu_item(name, url, **)
      Redmine::MenuManager::MenuItem.new(name, url, { skip_permissions_check: true, ** })
    end

    before do
      allow(Redmine::MenuManager).to receive(:items).with(:test_menu, project).and_return(root_node)
      nodes.each { root_node << it }
    end

    context "without a project" do
      let(:nodes) do
        [
          menu_item(:account, { controller: "/my", action: "account" }),
          menu_item(:my_page, :my_page_path),
          menu_item(:external, "https://example.com/x"),
          menu_item(:kittens, "/angular_kittens"),
          menu_item(:empty, ""),
          menu_item(:without_url, nil),
          menu_item(:anchored, anchored_url),
          menu_item(:unroutable_partial, { controller: "/projects", action: "show" }, partial: "some/partial"),
          menu_item(:named_route, :projects)
        ]
      end
      let(:anchored_url) { [:new, :project, { anchor: "details" }] }

      it "builds a path for a hash url" do
        expect(hrefs[0]).to eq("/my/account")
      end

      it "calls the route helper for a symbol url" do
        expect(hrefs[1]).to eq("/my/page")
      end

      it "leaves string urls untouched" do
        expect(hrefs[2..4]).to eq(["https://example.com/x", "/angular_kittens", ""])
      end

      it "returns # for a nil url" do
        expect(hrefs[5]).to eq("#")
      end

      it "passes trailing options of an array url on without changing the registered array" do
        expect(hrefs[6]).to eq("/projects/new#details")
        expect(anchored_url).to eq([:new, :project, { anchor: "details" }])
      end

      it "resolves a symbol that names a route rather than a route helper" do
        expect(hrefs[8]).to eq("/projects")
      end

      it "builds no link for an entry that is rendered as a partial" do
        expect(hrefs[7]).to be_nil
      end

      it "resolves the entries for the current user" do
        expect(helper.menu_entries(:test_menu)).to all(be_a(OpenProject::Menu::Entry))
      end
    end

    context "with a project" do
      let(:project) { build_stubbed(:project) }
      let(:nodes) do
        [
          menu_item(:news, { controller: "/news", action: "index" }),
          menu_item(:new_board, ->(project) { [:new, project, :work_package_board] })
        ]
      end

      it "merges the project into a hash url" do
        expect(hrefs[0]).to eq("/projects/#{project.identifier}/news")
      end

      it "builds a path for an array url" do
        expect(hrefs[1]).to eq("/projects/#{project.identifier}/boards/new")
      end
    end

    context "with a node registered for an engine" do
      let(:engine_routes) { instance_double(ActionDispatch::Routing::RoutesProxy) }
      let(:nodes) do
        [
          menu_item(:notes, { controller: "/notes", action: "index" }, engine: :fake_engine),
          menu_item(:new_note, %i[new note], engine: :fake_engine)
        ]
      end

      before do
        routes = engine_routes
        helper.define_singleton_method(:fake_engine) { routes }
        allow(engine_routes).to receive(:url_for)
          .with({ controller: "/notes", action: "index", only_path: true }).and_return("/tools/notes")
        allow(engine_routes).to receive(:polymorphic_path).with(%i[new note], {}).and_return("/tools/notes/new")
      end

      it "builds hash and array urls through the node's engine" do
        expect(hrefs).to eq(["/tools/notes", "/tools/notes/new"])
      end

      context "with a project and a non-default project param" do
        let(:project) { build_stubbed(:project) }
        let(:nodes) { [menu_item(:note, { controller: "/notes", action: "show" }, engine: :fake_engine, param: :id)] }

        before do
          allow(engine_routes).to receive(:url_for)
            .with({ id: project, controller: "/notes", action: "show", only_path: true }).and_return("/tools/notes/1")
        end

        it "merges the project under that param" do
          expect(hrefs).to eq(["/tools/notes/1"])
        end
      end
    end
  end
end
