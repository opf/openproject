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

RSpec.describe OpenProject::Menu::Resolver do
  subject(:entries) { resolver.entries(href:) }

  let(:resolver) { described_class.new(menu: :test_menu, project:, user: current_user, nodes: root_node.children) }
  let(:href) { ->(node) { "/#{node.name}" } }
  let(:root_node) { menu_item(:root, nil) }
  let(:project) { build_stubbed(:project) }
  let(:allowed_projects) { [project] }
  let(:allowed_urls) { ["/allowed"] }

  let!(:fake_permission) do
    OpenProject::AccessControl::Permission.new(:fake_permission, { test: :index }, permissible_on: :project)
  end

  current_user { build_stubbed(:user) }

  before do
    allow(Authorization).to receive(:permissions_for).and_return([])

    allowed_urls.each do |url|
      allow(Authorization).to receive(:permissions_for).with(url, any_args).and_return([fake_permission])
    end

    allow(Authorization).to receive(:permissions_for).with(fake_permission).and_return([fake_permission])
    allow(Authorization).to receive(:permissions_for).with(:fake_permission).and_return([fake_permission])

    mock_permissions_for(current_user) do |mock|
      allowed_projects.each do |allowed_project|
        mock.allow_in_project :fake_permission, project: allowed_project
      end
    end
  end

  def menu_item(name, url, **options)
    Redmine::MenuManager::MenuItem.new(name, url, options)
  end

  def names(entries) = entries.map { it.node.name }

  describe "#entries" do
    context "with a flat menu" do
      before do
        root_node << menu_item(:first, "/allowed")
        root_node << menu_item(:denied, "/forbidden")
        root_node << menu_item(:failing, "/allowed", if: proc { false })
        root_node << menu_item(:second, "/allowed")
      end

      it "keeps the allowed items in order, without children" do
        expect(names(entries)).to eq(%i[first second])
        expect(entries.map(&:children)).to all(be_empty)
      end

      it "links every entry to itself" do
        expect(entries.map(&:href)).to eq(["/first", "/second"])
      end
    end

    context "with an item hidden by configuration",
            with_config: { "hidden_menu_items" => { "test_menu" => ["hidden"] } } do
      before do
        root_node << menu_item(:hidden, "/allowed")
        root_node << menu_item(:shown, "/allowed")
      end

      it "drops it" do
        expect(names(entries)).to eq([:shown])
      end
    end

    context "with a denied deeplinkable parent" do
      let(:first_child_options) { {} }

      before do
        parent = menu_item(:parent, "/forbidden", allow_deeplink: true)
        parent << menu_item(:first, "/allowed", **first_child_options)
        parent << menu_item(:second, "/allowed")
        root_node << parent
      end

      it "gives the parent its first allowed child's target and href" do
        expect(entries.first).to have_attributes(href: "/first")
        expect(entries.first.target.name).to eq(:first)
      end

      context "when the first permitted child is hidden by configuration",
              with_config: { "hidden_menu_items" => { "test_menu" => ["first"] } } do
        it "targets the second child" do
          expect(names(entries)).to eq([:parent])
          expect(entries.first.target.name).to eq(:second)
          expect(entries.first.href).to eq("/second")
          expect(names(entries.first.children)).to eq([:second])
        end
      end

      context "when the first permitted child fails its condition" do
        let(:first_child_options) { { if: proc { false } } }

        it "targets the second child" do
          expect(entries.first.target.name).to eq(:second)
          expect(names(entries.first.children)).to eq([:second])
        end
      end

      context "when no child is visible",
              with_config: { "hidden_menu_items" => { "test_menu" => ["first", "second"] } } do
        it "drops the parent" do
          expect(entries).to be_empty
        end
      end
    end

    context "with an allowed parent" do
      before do
        parent = menu_item(:parent, "/allowed")
        parent << menu_item(:child, "/allowed")
        parent << menu_item(:denied_partial, "/forbidden", partial: "some/partial")
        root_node << parent
      end

      it "targets the parent itself" do
        expect(entries.first.target.name).to eq(:parent)
        expect(entries.first.href).to eq("/parent")
      end

      it "drops partial children whose own action is denied" do
        expect(names(entries.first.children)).to eq([:child])
      end
    end

    context "with a denied deeplinkable child whose first grandchild is hidden",
            with_config: { "hidden_menu_items" => { "test_menu" => ["first_grandchild"] } } do
      before do
        parent = menu_item(:parent, "/forbidden", allow_deeplink: true)
        child = menu_item(:child, "/forbidden", allow_deeplink: true)
        child << menu_item(:first_grandchild, "/allowed")
        child << menu_item(:second_grandchild, "/allowed")
        parent << child
        root_node << parent
      end

      it "targets the second grandchild from the child" do
        child_entry = entries.first.children.first

        expect(child_entry.node.name).to eq(:child)
        expect(child_entry.target.name).to eq(:second_grandchild)
      end

      it "keeps the parent with the same target" do
        expect(names(entries)).to eq([:parent])
        expect(entries.first.target.name).to eq(:second_grandchild)
        expect(entries.first.href).to eq("/second_grandchild")
      end
    end

    context "with a denied deeplinkable parent whose only eligible child is a partial" do
      before do
        parent = menu_item(:parent, "/forbidden", allow_deeplink: true)
        parent << menu_item(:partial_child, "/allowed", partial: "some/partial")
        root_node << parent
      end

      it "drops the parent" do
        expect(entries).to be_empty
      end
    end

    context "with a denied deeplinkable parent whose first eligible child is a heading" do
      before do
        parent = menu_item(:parent, "/forbidden", allow_deeplink: true)
        parent << menu_item(:heading_child, "/allowed", is_heading: true)
        parent << menu_item(:second, "/allowed")
        root_node << parent
      end

      it "targets the first linked child" do
        expect(entries.first.target.name).to eq(:second)
        expect(entries.first.href).to eq("/second")
      end
    end

    context "with a denied deeplinkable parent whose only eligible child is a heading" do
      before do
        parent = menu_item(:parent, "/forbidden", allow_deeplink: true)
        parent << menu_item(:heading_child, "/allowed", is_heading: true)
        root_node << parent
      end

      it "drops the parent" do
        expect(entries).to be_empty
      end
    end

    context "with child menus" do
      let(:child_menus) do
        proc { [menu_item(:extra, "/allowed"), menu_item(:denied_extra, "/forbidden")] }
      end

      before do
        root_node << menu_item(:parent, "/allowed", children: child_menus)
      end

      it "adds the permitted items as child entries" do
        child_entries = entries.first.children

        expect(names(child_entries)).to eq([:extra])
        expect(child_entries.first.target.name).to eq(:extra)
        expect(child_entries.first.href).to eq("/extra")
      end

      context "when the child menus are not an array" do
        let(:child_menus) { proc { menu_item(:extra, "/allowed") } }

        it "raises a menu error" do
          expect { entries }.to raise_error(Redmine::MenuManager::MenuError)
        end
      end

      context "when the child menus contain something other than a menu item" do
        let(:child_menus) { proc { [Object.new] } }

        it "raises a menu error" do
          expect { entries }.to raise_error(Redmine::MenuManager::MenuError)
        end
      end

      context "when the child menus are not an array and there is no user" do
        let(:resolver) { described_class.new(menu: :test_menu, nodes: root_node.children) }
        let(:child_menus) { proc { menu_item(:extra, "/allowed") } }

        it "raises a menu error" do
          expect { entries }.to raise_error(Redmine::MenuManager::MenuError)
        end
      end
    end

    context "with a denied deeplinkable parent whose first child menu items are ineligible",
            with_config: { "hidden_menu_items" => { "test_menu" => ["hidden_extra"] } } do
      let(:child_menus) do
        proc do
          [
            menu_item(:failing_extra, "/allowed", if: proc { false }),
            menu_item(:hidden_extra, "/allowed"),
            menu_item(:extra, "/allowed")
          ]
        end
      end

      before do
        root_node << menu_item(:parent, "/forbidden", allow_deeplink: true, children: child_menus)
      end

      it "excludes them and targets the next eligible item" do
        expect(names(entries.first.children)).to eq([:extra])
        expect(entries.first.target.name).to eq(:extra)
      end
    end

    context "with a denied, non-deeplinkable parent with child menus" do
      let(:child_menus) { instance_spy(Proc) }

      before do
        root_node << menu_item(:parent, "/forbidden", children: child_menus)
      end

      it "drops the parent without calling the child menus" do
        expect(entries).to be_empty
        expect(child_menus).not_to have_received(:call)
      end
    end

    context "with a hidden branch",
            with_config: { "hidden_menu_items" => { "test_menu" => ["hidden_child"] } } do
      before do
        parent = menu_item(:parent, "/allowed")
        visible_child = menu_item(:visible_child, "/allowed")
        visible_child << menu_item(:visible_grandchild, "/allowed")
        hidden_child = menu_item(:hidden_child, "/allowed")
        hidden_child << menu_item(:hidden_grandchild, "/allowed")
        parent << visible_child
        parent << hidden_child
        root_node << parent
      end

      it "lists only surviving descendants" do
        expect(entries.first.descendant_names).to contain_exactly(:visible_child, :visible_grandchild)
      end
    end

    context "with items that differ in how their permission is decided" do
      before do
        root_node << menu_item(:skipped, "/forbidden", skip_permissions_check: true)
        root_node << menu_item(:denied, "/forbidden")
        root_node << menu_item(:partial_nil, nil, partial: "some/partial")
      end

      context "with a user who has no permission in the project" do
        let(:allowed_projects) { [] }

        it "keeps the skipped item and the item without a url" do
          expect(names(entries)).to eq(%i[skipped partial_nil])
        end
      end

      context "without a user in a project" do
        subject(:entries) do
          described_class.new(menu: :test_menu, project:, user: nil, nodes: root_node.children).entries(href:)
        end

        it "keeps only the skipped item" do
          expect(names(entries)).to eq([:skipped])
        end
      end

      context "without a project and without a user" do
        subject(:entries) do
          described_class.new(menu: :test_menu, user: nil, nodes: root_node.children).entries(href:)
        end

        it "keeps every candidate" do
          expect(names(entries)).to eq(%i[skipped denied partial_nil])
        end
      end
    end

    context "without a project" do
      let(:project) { nil }
      let(:allowed_projects) { [] }

      context "with an item without a permission mapping" do
        before do
          root_node << menu_item(:unmapped, "/unmapped")
        end

        it "keeps it and targets it" do
          expect(names(entries)).to eq([:unmapped])
          expect(entries.first.target.name).to eq(:unmapped)
        end
      end

      context "with a top-level partial item without a url" do
        before do
          root_node << menu_item(:custom_partial, nil, partial: "test/menu_partial")
        end

        let(:href) { ->(node) { raise "no link expected for #{node.name}" } }

        it "keeps it as a partial entry without building a link" do
          expect(entries.first).to have_attributes(href: nil, partial?: true)
        end
      end

      context "with a child menu item that needs a project permission" do
        let(:allowed_projects) { [build_stubbed(:project)] }

        before do
          root_node << menu_item(:parent, "/unmapped", children: proc { [menu_item(:extra, "/allowed")] })
        end

        it "does not show the child" do
          expect(names(entries)).to eq([:parent])
          expect(entries.first.children).to be_empty
        end

        it "adds no child either without a user" do
          entries = described_class.new(menu: :test_menu, user: nil, nodes: root_node.children).entries(href:)

          expect(names(entries)).to eq([:parent])
          expect(entries.first.children).to be_empty
        end
      end
    end
  end

  describe "#entries for a heading" do
    let(:project) { nil }
    let(:allowed_projects) { [] }
    let(:href) { ->(node) { raise "no link expected for #{node.name}" } }

    before { root_node << menu_item(:heading, { controller: "/projects", action: "show" }, is_heading: true) }

    it "builds no link" do
      expect(entries.first).to have_attributes(name: :heading, href: nil)
    end
  end

  describe "#allowed? with child menus" do
    let(:child_menus) { instance_spy(Proc) }

    before do
      parent = menu_item(:parent, "/allowed", children: child_menus)
      parent << menu_item(:child, "/allowed", if: ->(_) { raise "child must not be resolved" })
      root_node << parent
    end

    it "does not resolve the children of a node that is allowed itself" do
      expect(resolver.allowed?(root_node.children.first)).to be(true)
      expect(child_menus).not_to have_received(:call)
    end
  end

  describe "#nodes" do
    before do
      root_node << menu_item(:first, "/allowed")
      root_node << menu_item(:denied, "/forbidden")
      root_node << menu_item(:passing, "/allowed", if: proc { true })
      root_node << menu_item(:failing, "/allowed", if: proc { false })
    end

    it "returns the allowed top-level nodes" do
      expect(resolver.nodes).to eq(root_node.children.values_at(0, 2))
    end

    it "returns the nodes of the entries" do
      expect(resolver.nodes).to eq(entries.map(&:node))
    end
  end

  describe "#allowed?" do
    subject(:resolver) { described_class.new(project:, user: current_user) }

    it "is true for an allowed node" do
      expect(resolver.allowed?(menu_item(:node, "/allowed"))).to be(true)
    end

    it "is false for a denied node" do
      expect(resolver.allowed?(menu_item(:node, "/forbidden"))).to be(false)
    end

    it "is false for a node failing its condition" do
      expect(resolver.allowed?(menu_item(:node, "/allowed", if: proc { false }))).to be(false)
    end

    it "is true for a denied deeplink parent with an allowed child" do
      parent = menu_item(:parent, "/forbidden", allow_deeplink: true)
      parent << menu_item(:child, "/allowed")

      expect(resolver.allowed?(parent)).to be(true)
    end

    it "agrees with the entries for a denied deeplink parent whose only allowed child fails its condition" do
      parent = menu_item(:parent, "/forbidden", allow_deeplink: true)
      parent << menu_item(:child, "/allowed", if: proc { false })

      expect(resolver.allowed?(parent)).to be(false)
      expect(described_class.new(project:, user: current_user, nodes: [parent]).entries(href:)).to be_empty
    end

    it "is true for any node passing its condition when there is no project" do
      expect(described_class.new(user: current_user).allowed?(menu_item(:node, "/forbidden"))).to be(true)
    end
  end

  describe "#visible?" do
    subject(:resolver) { described_class.new(menu: :test_menu) }

    let(:node) { menu_item(:child, "/allowed") }

    it "is true without hidden menu items" do
      expect(resolver.visible?(node)).to be(true)
    end

    context "when the node is hidden by configuration",
            with_config: { "hidden_menu_items" => { "test_menu" => ["child"] } } do
      it "is false" do
        expect(resolver.visible?(node)).to be(false)
      end
    end
  end

  it "answers the predicates without loading a menu" do
    allow(Redmine::MenuManager).to receive(:items)
    node = menu_item(:node, "/allowed")

    described_class.new(project:, user: current_user).allowed?(node)
    described_class.new(menu: :test_menu).visible?(node)

    expect(Redmine::MenuManager).not_to have_received(:items)
  end

  it "loads the registered menu when no nodes are given" do
    root_node << menu_item(:first, "/allowed")
    allow(Redmine::MenuManager).to receive(:items).with(:test_menu, project).and_return(root_node)

    resolver = described_class.new(menu: :test_menu, project:, user: current_user)

    expect(resolver.entries(href:).map(&:name)).to eq([:first])
  end
end
