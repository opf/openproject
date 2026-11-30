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
    # Stub the current menu item in the controller
    def @controller.current_menu_item
      :index
    end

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

  describe "#render_menu" do
    let(:project) { build_stubbed(:project) }
    let(:allowed_projects) { [project] }
    let(:allowed_urls) { ["/test"] }

    let(:root_node) do
      Redmine::MenuManager::MenuItem.new(:root_node, nil, {})
    end

    before do
      allow(Redmine::MenuManager)
        .to receive(:items)
              .with(:test_menu, project)
              .and_return(root_node)
    end

    context "with parent and children" do
      before do
        parent = Redmine::MenuManager::MenuItem.new(:parent_node, "/test", {})
        root_node << parent

        children.each do |child|
          parent << child
        end
      end

      context "when children are visible" do
        let(:children) do
          [
            Redmine::MenuManager::MenuItem.new("test_child1", allowed_urls[0], {}),
            Redmine::MenuManager::MenuItem.new("test_child2", allowed_urls[0], {}),
            Redmine::MenuManager::MenuItem.new("test_child3", allowed_urls[0], {})
          ]
        end

        let(:expected) do
          <<~HTML.squish
            <ul class="menu_root open" data-menus--main-target="root">
              <li data-name="parent_node" data-menus--main-target="item">
                <div class="main-item-wrapper" id="parent_node-wrapper">
                  <a class="parent-node-menu-item op-menu--item-action" title="Parent node" data-test-selector="op-menu--item-action" href="/test">
                    <span class="op-menu--item-title">
                      <span class="ellipsis">Parent node</span>
                    </span>
                  </a>
                  <button class="toggler main-menu-toggler" type="button" aria-label="Open Parent node sub-menu" data-action="menus--main#descend" data-test-selector="main-menu-toggler--parent_node">
                    <svg aria-hidden="true" height="16" viewBox="0 0 16 16" version="1.1" width="16" data-component="Octicon" data-view-component="true" class="octicon octicon-arrow-right">
                      <path d="M8.22 2.97a.75.75 0 0 1 1.06 0l4.25 4.25a.75.75 0 0 1 0 1.06l-4.25 4.25a.75.75 0 0 1-1.042-.018.75.75 0 0 1-.018-1.042l2.97-2.97H3.75a.75.75 0 0 1 0-1.5h7.44L8.22 4.03a.75.75 0 0 1 0-1.06"></path>
                    </svg>
                  </button>
                </div>
                <div class="main-menu--children-menu-header">
                  <a href="#" tabindex="0" aria-label="Go back one menu level" class="main-menu--arrow-left-to-project" data-action="menus--main#ascend keydown.enter-&gt;menus--main#ascend" data-tour-selector="main-menu--arrow-left_parent_node" data-test-selector="main-menu--arrow-left-to-project">
                    <svg aria-hidden="true" height="16" viewBox="0 0 16 16" version="1.1" width="16" data-component="Octicon" data-view-component="true" class="octicon octicon-arrow-left">
                      <path d="M7.78 12.53a.75.75 0 0 1-1.06 0L2.47 8.28a.75.75 0 0 1 0-1.06l4.25-4.25a.75.75 0 0 1 1.042.018.75.75 0 0 1 .018 1.042L4.81 7h7.44a.75.75 0 0 1 0 1.5H4.81l2.97 2.97a.75.75 0 0 1 0 1.06"></path>
                    </svg>
                  </a>
                  <a class="main-menu--parent-node ellipsis" href="/test">Parent node</a>
                </div>
                <ul class="main-menu--children">
                  <li class="main-menu-item" data-name="test_child1">
                    <a class="test-child1-menu-item op-menu--item-action" title="Test child1" data-test-selector="op-menu--item-action" href="/test">
                      <span class="op-menu--item-title">
                        <span class="ellipsis">Test child1</span>
                      </span>
                    </a>
                  </li>
                  <li class="main-menu-item" data-name="test_child2">
                    <a class="test-child2-menu-item op-menu--item-action" title="Test child2" data-test-selector="op-menu--item-action" href="/test">
                      <span class="op-menu--item-title">
                        <span class="ellipsis">Test child2</span>
                      </span>
                    </a>
                  </li>
                  <li class="main-menu-item" data-name="test_child3">
                    <a class="test-child3-menu-item op-menu--item-action" title="Test child3" data-test-selector="op-menu--item-action" href="/test">
                      <span class="op-menu--item-title">
                        <span class="ellipsis">Test child3</span>
                      </span>
                    </a>
                  </li>
                </ul>
              </li>
            </ul>
          HTML
        end

        it "returns only the allowed child items" do
          expect(render_menu(:test_menu, project))
            .to be_html_eql(expected)
        end
      end

      context "when all children are not visible" do
        let(:children) do
          [
            Redmine::MenuManager::MenuItem.new("test_child1", allowed_urls[0], if: proc { false }),
            Redmine::MenuManager::MenuItem.new("test_child2", allowed_urls[0], if: proc { false }),
            Redmine::MenuManager::MenuItem.new("test_child3", allowed_urls[0], if: proc { false })
          ]
        end

        let(:expected) do
          <<~HTML.squish
            <ul class="menu_root open" data-menus--main-target="root">
              <li class="main-menu-item" data-name="parent_node">
                <a class="parent-node-menu-item op-menu--item-action" title="Parent node" data-test-selector="op-menu--item-action" href="/test">
                  <span class="op-menu--item-title">
                    <span class="ellipsis">Parent node</span>
                  </span>
                </a>
              </li>
            </ul>
          HTML
        end

        it "returns only the allowed child items" do
          expect(render_menu(:test_menu, project))
            .to be_html_eql(expected)
        end
      end
    end
  end

  describe "#render_single_menu_node" do
    let(:item) { Redmine::MenuManager::MenuItem.new(:testing, "/test", caption: "This is a test", badge:) }

    context "without badge" do
      let(:badge) { nil }

      let(:expected) do
        <<~HTML
          <a class="testing-menu-item op-menu--item-action" title="This is a test" data-test-selector="op-menu--item-action" href="/test">
            <span class="op-menu--item-title">
              <span class="ellipsis">This is a test</span>
            </span>
          </a>
        HTML
      end

      it "renders" do
        expect(render_single_menu_node(item))
          .to be_html_eql(expected)
      end
    end

    context "with badge" do
      let(:badge) { "label_me" }

      let(:expected) do
        <<~HTML
          <a class="testing-menu-item op-menu--item-action" title="This is a test" data-test-selector="op-menu--item-action" href="/test">
            <span class="op-menu--item-title op-menu--item-title_has-badge">
              <span class="ellipsis">This is a test</span>
              <span class="main-item--badge">me</span>
            </span>
          </a>
        HTML
      end

      it "renders" do
        expect(render_single_menu_node(item))
          .to be_html_eql(expected)
      end
    end
  end

  describe "#render_menu_node" do
    context "for a single item" do
      let(:item) { Redmine::MenuManager::MenuItem.new(:single_node, "/test", {}) }

      let(:expected) do
        <<~HTML.squish
          <li class="main-menu-item" data-name="single_node">
            <a class="single-node-menu-item op-menu--item-action" title="Single node" data-test-selector="op-menu--item-action" href="/test">
              <span class="op-menu--item-title">
                <span class="ellipsis">Single node</span>
              </span>
            </a>
          </li>
        HTML
      end

      it "renders" do
        expect(render_menu_node(item, nil))
          .to be_html_eql(expected)
      end
    end

    context "for a node with nested items" do
      let(:item) do
        Redmine::MenuManager::MenuItem.new(:parent_node, "/test", {}).tap do |parent|
          parent << Redmine::MenuManager::MenuItem.new(:child_one_node, "/test", {})
          parent << Redmine::MenuManager::MenuItem.new(:child_two_node, "/test", {})
          parent << Redmine::MenuManager::MenuItem.new(:child_three_node, "/test", {})
          parent << Redmine::MenuManager::MenuItem.new(:child_three_inner_node, "/test", {})
        end
      end

      let(:expected) do
        <<~HTML.squish
          <li data-name="parent_node" data-menus--main-target="item">
            <div class="main-item-wrapper" id="parent_node-wrapper">
              <a class="parent-node-menu-item op-menu--item-action" title="Parent node" data-test-selector="op-menu--item-action"
                 href="/test">
                <span class="op-menu--item-title">
                  <span class="ellipsis">Parent node</span>
                </span>
              </a>
              <button class="toggler main-menu-toggler" type="button" data-action="menus--main#descend" data-test-selector="main-menu-toggler--parent_node" aria-label="Open Parent node sub-menu">
                <svg aria-hidden="true" height="16" viewBox="0 0 16 16" version="1.1" width="16" data-component="Octicon" data-view-component="true" class="octicon octicon-arrow-right">
                  <path d="M8.22 2.97a.75.75 0 0 1 1.06 0l4.25 4.25a.75.75 0 0 1 0 1.06l-4.25 4.25a.75.75 0 0 1-1.042-.018.75.75 0 0 1-.018-1.042l2.97-2.97H3.75a.75.75 0 0 1 0-1.5h7.44L8.22 4.03a.75.75 0 0 1 0-1.06"></path>
                </svg>
              </button>
            </div>
            <div class="main-menu--children-menu-header">
              <a class="main-menu--arrow-left-to-project" data-action="menus--main#ascend keydown.enter-&gt;menus--main#ascend" data-tour-selector="main-menu--arrow-left_parent_node" data-test-selector="main-menu--arrow-left-to-project" href="#" aria-label="Go back one menu level" tabindex="0">
                <svg aria-hidden="true" height="16" viewBox="0 0 16 16" version="1.1" width="16" data-component="Octicon" data-view-component="true" class="octicon octicon-arrow-left">
                  <path d="M7.78 12.53a.75.75 0 0 1-1.06 0L2.47 8.28a.75.75 0 0 1 0-1.06l4.25-4.25a.75.75 0 0 1 1.042.018.75.75 0 0 1 .018 1.042L4.81 7h7.44a.75.75 0 0 1 0 1.5H4.81l2.97 2.97a.75.75 0 0 1 0 1.06"></path>
                </svg>
              </a>
              <a class="main-menu--parent-node ellipsis" href="/test">Parent node</a>
            </div>
            <ul class="main-menu--children">
              <li class="main-menu-item" data-name="child_one_node">
                <a class="child-one-node-menu-item op-menu--item-action"
                   title="Child one node"
                   data-test-selector="op-menu--item-action" href="/test">
                  <span class="op-menu--item-title">
                    <span class="ellipsis">Child one node</span>
                  </span>
                </a>
              </li>
              <li class="main-menu-item" data-name="child_two_node">
                <a class="child-two-node-menu-item op-menu--item-action"
                   title="Child two node"
                   data-test-selector="op-menu--item-action" href="/test">
                  <span class="op-menu--item-title">
                    <span class="ellipsis">Child two node</span>
                  </span>
                </a>
              </li>
              <li class="main-menu-item" data-name="child_three_node">
                <a class="child-three-node-menu-item op-menu--item-action"
                   title="Child three node"
                   data-test-selector="op-menu--item-action"
                   href="/test">
                  <span class="op-menu--item-title">
                    <span class="ellipsis">Child three node</span>
                  </span>
                </a>
              </li>
              <li class="main-menu-item" data-name="child_three_inner_node">
                <a class="child-three-inner-node-menu-item op-menu--item-action" title="Child three inner node"
                   data-test-selector="op-menu--item-action" href="/test">
                  <span class="op-menu--item-title">
                    <span class="ellipsis">Child three inner node</span>
                  </span>
                </a>
              </li>
            </ul>
          </li>
        HTML
      end

      it "renders" do
        expect(render_menu_node(item, nil))
          .to be_html_eql(expected)
      end
    end

    context "for a node with nested disabled items" do
      let(:item) do
        Redmine::MenuManager::MenuItem.new(:parent_node, "/test", {}).tap do |parent|
          parent << Redmine::MenuManager::MenuItem.new(:child_one_node, "/test", if: proc { false })
          parent << Redmine::MenuManager::MenuItem.new(:child_two_node, "/test", if: proc { false })
          parent << Redmine::MenuManager::MenuItem.new(:child_three_node, "/test", if: proc { false })
          parent << Redmine::MenuManager::MenuItem.new(:child_three_inner_node, "/test", if: proc { false })
        end
      end

      let(:expected) do
        <<~HTML.squish
          <li class="main-menu-item" data-name="parent_node">
            <a class="parent-node-menu-item op-menu--item-action" title="Parent node" data-test-selector="op-menu--item-action" href="/test">
              <span class="op-menu--item-title">
                <span class="ellipsis">Parent node</span>
              </span>
            </a>
          </li>
        HTML
      end

      it "renders it as a single item" do
        expect(render_menu_node(item, nil))
          .to be_html_eql(expected)
      end
    end

    context "for a node with children" do
      let(:project) { build_stubbed(:project) }

      let(:allowed_projects) { [project] }
      let(:allowed_urls) { ["/test"] }

      let(:item) do
        Redmine::MenuManager::MenuItem
          .new(:parent_node,
               allowed_urls[0],
               children: Proc.new do |_p|
                 Array.new(3) do |time|
                   Redmine::MenuManager::MenuItem
                     .new("test_child_#{time}",
                          allowed_urls[0],
                          {})
                 end
               end)
      end

      let(:expected) do
        <<~HTML.squish
          <li data-name="parent_node" data-menus--main-target="item">
            <div class="main-item-wrapper" id="parent_node-wrapper">
              <a class="parent-node-menu-item op-menu--item-action"
                 title="Parent node" data-test-selector="op-menu--item-action"
                 href="/test">
                <span class="op-menu--item-title">
                  <span class="ellipsis">Parent node</span>
                </span>
              </a>
              <button class="toggler main-menu-toggler" type="button" data-action="menus--main#descend" data-test-selector="main-menu-toggler--parent_node" aria-label="Open Parent node sub-menu">
                <svg aria-hidden="true" height="16" viewBox="0 0 16 16" version="1.1" width="16" data-component="Octicon" data-view-component="true" class="octicon octicon-arrow-right">
                  <path d="M8.22 2.97a.75.75 0 0 1 1.06 0l4.25 4.25a.75.75 0 0 1 0 1.06l-4.25 4.25a.75.75 0 0 1-1.042-.018.75.75 0 0 1-.018-1.042l2.97-2.97H3.75a.75.75 0 0 1 0-1.5h7.44L8.22 4.03a.75.75 0 0 1 0-1.06"></path>
                </svg>
              </button>
            </div>
            <div class="main-menu--children-menu-header">
              <a class="main-menu--arrow-left-to-project"
                 data-action="menus--main#ascend keydown.enter-&gt;menus--main#ascend"
                 data-tour-selector="main-menu--arrow-left_parent_node"
                 data-test-selector="main-menu--arrow-left-to-project"
                 href="#" aria-label="Go back one menu level" tabindex="0">
                <svg aria-hidden="true" height="16" viewBox="0 0 16 16" version="1.1" width="16" data-component="Octicon" data-view-component="true" class="octicon octicon-arrow-left">
                  <path d="M7.78 12.53a.75.75 0 0 1-1.06 0L2.47 8.28a.75.75 0 0 1 0-1.06l4.25-4.25a.75.75 0 0 1 1.042.018.75.75 0 0 1 .018 1.042L4.81 7h7.44a.75.75 0 0 1 0 1.5H4.81l2.97 2.97a.75.75 0 0 1 0 1.06"></path>
                </svg>
              </a>
              <a class="main-menu--parent-node ellipsis" href="/test">Parent node</a></div>
            <ul class="main-menu--children unattached">
              <li><a class="test-child-0-menu-item" href="/test">Test child 0</a></li>
              <li><a class="test-child-1-menu-item" href="/test">Test child 1</a></li>
              <li><a class="test-child-2-menu-item" href="/test">Test child 2</a></li>
            </ul>
          </li>
        HTML
      end

      it "renders" do
        expect(render_menu_node(item, project))
          .to be_html_eql(expected)
      end
    end

    context "for a node with nested items and children" do
      let(:project) { build_stubbed(:project) }

      let(:allowed_projects) { [project] }
      let(:allowed_urls) { ["/test"] }

      let(:item) do
        parent_node = Redmine::MenuManager::MenuItem
                        .new(:parent_node,
                             allowed_urls[0],
                             children: Proc.new do |_p|
                               Array.new(3) do |time|
                                 Redmine::MenuManager::MenuItem
                                   .new("test_child_#{time}",
                                        allowed_urls[0],
                                        {})
                               end
                             end)

        parent_node << Redmine::MenuManager::MenuItem
                         .new(:child_node,
                              allowed_urls[0],
                              children: Proc.new do |_p|
                                Array.new(6) do |time|
                                  Redmine::MenuManager::MenuItem
                                    .new("test_dynamic_child_#{time}",
                                         allowed_urls[0],
                                         {})
                                end
                              end)
        parent_node
      end

      let(:expected) do
        <<~HTML.squish
           <li data-name="parent_node" data-menus--main-target="item">
            <div class="main-item-wrapper" id="parent_node-wrapper">
              <a class="parent-node-menu-item op-menu--item-action"
                 title="Parent node" data-test-selector="op-menu--item-action"
                 href="/test">
                <span class="op-menu--item-title">
                  <span class="ellipsis">Parent node</span>
                </span>
              </a>
              <button class="toggler main-menu-toggler" type="button" data-action="menus--main#descend" data-test-selector="main-menu-toggler--parent_node" aria-label="Open Parent node sub-menu">
                <svg aria-hidden="true" height="16" viewBox="0 0 16 16" version="1.1" width="16" data-component="Octicon" data-view-component="true" class="octicon octicon-arrow-right">
                  <path d="M8.22 2.97a.75.75 0 0 1 1.06 0l4.25 4.25a.75.75 0 0 1 0 1.06l-4.25 4.25a.75.75 0 0 1-1.042-.018.75.75 0 0 1-.018-1.042l2.97-2.97H3.75a.75.75 0 0 1 0-1.5h7.44L8.22 4.03a.75.75 0 0 1 0-1.06"></path>
                </svg>
              </button>
            </div>
            <div class="main-menu--children-menu-header">
              <a class="main-menu--arrow-left-to-project" data-action="menus--main#ascend keydown.enter-&gt;menus--main#ascend" data-tour-selector="main-menu--arrow-left_parent_node" data-test-selector="main-menu--arrow-left-to-project" href="#" aria-label="Go back one menu level" tabindex="0">
                <svg aria-hidden="true" height="16" viewBox="0 0 16 16" version="1.1" width="16" data-component="Octicon" data-view-component="true" class="octicon octicon-arrow-left">
                  <path d="M7.78 12.53a.75.75 0 0 1-1.06 0L2.47 8.28a.75.75 0 0 1 0-1.06l4.25-4.25a.75.75 0 0 1 1.042.018.75.75 0 0 1 .018 1.042L4.81 7h7.44a.75.75 0 0 1 0 1.5H4.81l2.97 2.97a.75.75 0 0 1 0 1.06"></path>
                </svg>
              </a>
              <a class="main-menu--parent-node ellipsis" href="/test">Parent node</a></div>
            <ul class="main-menu--children">
              <li data-name="child_node" data-menus--main-target="item">
                <div class="main-item-wrapper" id="child_node-wrapper">
                  <a class="child-node-menu-item op-menu--item-action"
                     title="Child node"
                     data-test-selector="op-menu--item-action"
                     href="/test">
                    <span class="op-menu--item-title">
                      <span class="ellipsis">Child node</span>
                    </span>
                  </a>
                  <button class="toggler main-menu-toggler" type="button" data-action="menus--main#descend" data-test-selector="main-menu-toggler--child_node" aria-label="Open Child node sub-menu">
                    <svg aria-hidden="true" height="16" viewBox="0 0 16 16" version="1.1" width="16" data-component="Octicon" data-view-component="true" class="octicon octicon-arrow-right">
                      <path d="M8.22 2.97a.75.75 0 0 1 1.06 0l4.25 4.25a.75.75 0 0 1 0 1.06l-4.25 4.25a.75.75 0 0 1-1.042-.018.75.75 0 0 1-.018-1.042l2.97-2.97H3.75a.75.75 0 0 1 0-1.5h7.44L8.22 4.03a.75.75 0 0 1 0-1.06"></path>
                    </svg>
                  </button>
                </div>
                <div class="main-menu--children-menu-header">
                  <a class="main-menu--arrow-left-to-project" data-action="menus--main#ascend keydown.enter-&gt;menus--main#ascend" data-tour-selector="main-menu--arrow-left_child_node" href="#" aria-label="Go back one menu level" data-test-selector="main-menu--arrow-left-to-project" tabindex="0">
                    <svg aria-hidden="true" height="16" viewBox="0 0 16 16" version="1.1" width="16" data-component="Octicon" data-view-component="true" class="octicon octicon-arrow-left">
                      <path d="M7.78 12.53a.75.75 0 0 1-1.06 0L2.47 8.28a.75.75 0 0 1 0-1.06l4.25-4.25a.75.75 0 0 1 1.042.018.75.75 0 0 1 .018 1.042L4.81 7h7.44a.75.75 0 0 1 0 1.5H4.81l2.97 2.97a.75.75 0 0 1 0 1.06"></path>
                    </svg>
                  </a>
                  <a class="main-menu--parent-node ellipsis" href="/test">Child node</a>
                </div>
                <ul class="main-menu--children unattached">
                  <li><a class="test-dynamic-child-0-menu-item" href="/test">Test dynamic child 0</a></li>
                  <li><a class="test-dynamic-child-1-menu-item" href="/test">Test dynamic child 1</a></li>
                  <li><a class="test-dynamic-child-2-menu-item" href="/test">Test dynamic child 2</a></li>
                  <li><a class="test-dynamic-child-3-menu-item" href="/test">Test dynamic child 3</a></li>
                  <li><a class="test-dynamic-child-4-menu-item" href="/test">Test dynamic child 4</a></li>
                  <li><a class="test-dynamic-child-5-menu-item" href="/test">Test dynamic child 5</a></li>
                </ul>
              </li>
            </ul>
            <div class="main-menu--children-menu-header">
              <a class="main-menu--arrow-left-to-project"
                 data-action="menus--main#ascend keydown.enter-&gt;menus--main#ascend"
                 data-tour-selector="main-menu--arrow-left_parent_node"
                 data-test-selector="main-menu--arrow-left-to-project" href="#" aria-label="Go back one menu level" tabindex="0">
                <svg aria-hidden="true" height="16" viewBox="0 0 16 16" version="1.1" width="16" data-component="Octicon" data-view-component="true" class="octicon octicon-arrow-left">
                  <path d="M7.78 12.53a.75.75 0 0 1-1.06 0L2.47 8.28a.75.75 0 0 1 0-1.06l4.25-4.25a.75.75 0 0 1 1.042.018.75.75 0 0 1 .018 1.042L4.81 7h7.44a.75.75 0 0 1 0 1.5H4.81l2.97 2.97a.75.75 0 0 1 0 1.06"></path>
                </svg>
              </a>
              <a class="main-menu--parent-node ellipsis" href="/test">Parent node</a>
            </div>
            <ul class="main-menu--children unattached">
              <li><a class="test-child-0-menu-item" href="/test">Test child 0</a></li>
              <li><a class="test-child-1-menu-item" href="/test">Test child 1</a></li>
              <li><a class="test-child-2-menu-item" href="/test">Test child 2</a></li>
            </ul>
          </li>
        HTML
      end

      it "renders" do
        expect(render_menu_node(item, project))
          .to be_html_eql(expected)
      end
    end

    context "for a node with children that is not an array" do
      let(:project) { build_stubbed(:project) }

      let(:allowed_projects) { [project] }
      let(:allowed_urls) { ["/test"] }

      let(:item) do
        Redmine::MenuManager::MenuItem
          .new(:parent_node,
               allowed_urls[0],
               children: Proc.new do |_p|
                 Redmine::MenuManager::MenuItem.new("test_child",
                                                    allowed_urls[0],
                                                    {})
               end)
      end

      it "causes an error" do
        expect { render_menu_node(item, project) }
          .to raise_error Redmine::MenuManager::MenuError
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
