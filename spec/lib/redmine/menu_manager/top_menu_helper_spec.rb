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

RSpec.describe Redmine::MenuManager::TopMenuHelper, type: :helper do
  def menu_item(name, url, **)
    Redmine::MenuManager::MenuItem.new(name, url, { skip_permissions_check: true, ** })
  end

  def stub_menu(menu, project, *nodes)
    root = Redmine::MenuManager::MenuItem.new(:root, nil, {})
    nodes.each { root << it }
    allow(Redmine::MenuManager).to receive(:items).with(menu, project).and_return(root)
  end

  current_user { build_stubbed(:admin) }

  before { helper.extend(Redmine::MenuManager::MenuHelper) }

  describe "#render_module_top_menu_node" do
    subject(:rendered) { Capybara.string(helper.render_module_top_menu_node) }

    it "links the registered modules by path" do
      expect(rendered).to have_link("Projects", href: "/projects", visible: :all)
    end

    context "with a my-context item and a heading" do
      before do
        stub_menu(:top_menu, nil,
                  menu_item(:mine, "/mine", caption: "Mine", context: :my),
                  menu_item(:plain, "/plain", caption: "Plain"),
                  menu_item(:heading, { controller: "/projects", action: "show" }, caption: "Plugin heading", is_heading: true),
                  menu_item(:after, "/after", caption: "After heading"))
      end

      it "keeps the links, the divider after the my-context group and the heading" do
        expect(rendered).to have_link("Mine", href: "/mine", visible: :all)
        expect(rendered).to have_link("Plain", href: "/plain", visible: :all)
        expect(rendered).to have_link("After heading", href: "/after", visible: :all)
        expect(rendered).to have_no_link("Plugin heading", visible: :all)
        expect(rendered).to have_text(:all, "Plugin heading")
        expect(rendered).to have_css("li.ActionList-sectionDivider", count: 1, visible: :all)
      end

      it "keeps every group inside the one list the menu button controls" do
        menu_button = rendered.find(:button, accessible_name: "Global modules", visible: :all)

        expect(rendered).to have_element(id: menu_button["aria-controls"], count: 1, visible: :all) { |list|
          list.has_link?("Plain", visible: :all) && list.has_link?("After heading", visible: :all)
        }
      end
    end
  end

  describe "#render_module_top_menu_node with registered options" do
    subject(:rendered) { Capybara.string(helper.render_module_top_menu_node) }

    before do
      stub_menu(:top_menu, nil,
                menu_item(:portfolios, "/portfolios", caption: "Portfolios", icon: "briefcase",
                                                      enterprise_feature: "portfolio_management",
                                                      html: { data: { turbo: false } }))
    end

    it "renders the item like every other registered menu item" do
      link = rendered.find_link("Portfolios", href: "/portfolios", visible: :all)

      expect(link[:class]).to include("portfolios-menu-item")
      expect(link["data-turbo"]).to eq("false")
      expect(link).to have_octicon(:briefcase, visible: :all)
      expect(link).to have_css("svg[role='img'][aria-label='Enterprise edition']", visible: :all)
    end
  end

  describe "#render_module_top_menu_node with a partial item" do
    subject(:rendered) { Capybara.string(helper.render_module_top_menu_node) }

    before do
      stub_menu(:top_menu, nil,
                menu_item(:plain, "/plain", caption: "Plain"),
                menu_item(:widget, "/my/page", caption: "Widget", partial: "test/widget"))
      controller.prepend_view_path(ActionView::FixtureResolver.new("test/_widget.html.erb" => "<p>widget partial</p>"))
    end

    it "renders the partial instead of a list item" do
      expect(rendered).to have_text(:all, "widget partial")
      expect(rendered).to have_no_button("Widget", visible: :all)
      expect(rendered).to have_link("Plain", href: "/plain", visible: :all)
    end
  end

  describe "#render_module_top_menu_node with only a partial item" do
    subject(:rendered) { Capybara.string(helper.render_module_top_menu_node) }

    before do
      stub_menu(:top_menu, nil,
                menu_item(:widget, "/my/page", caption: "Widget", partial: "test/widget"))
      controller.prepend_view_path(ActionView::FixtureResolver.new("test/_widget.html.erb" => "<p>widget partial</p>"))
    end

    it "renders the partial inside the list the menu button controls" do
      menu_button = rendered.find(:button, accessible_name: "Global modules", visible: :all)

      expect(rendered).to have_element(id: menu_button["aria-controls"], count: 1, visible: :all, text: "widget partial")
    end
  end

  describe "#render_module_top_menu_node without visible items" do
    before { stub_menu(:top_menu, nil) }

    it "renders nothing" do
      expect(helper.render_module_top_menu_node).to be_blank
    end
  end

  describe "#render_user_top_menu_node" do
    subject(:rendered) { Capybara.string(helper.render_user_top_menu_node) }

    before do
      stub_menu(:account_menu, nil,
                menu_item(:my_account, { controller: "/my", action: "account" }, caption: "Account"),
                menu_item(:revit_add_in, "", caption: "Revit add-in", icon: "package"),
                menu_item(:logout, :signout_path, caption: "Sign out", show_divider_before: true))
    end

    it "links the account items" do
      expect(rendered).to have_link("Account", href: "/my/account", visible: :all)
      expect(rendered).to have_link("Sign out", href: "/logout", visible: :all)
    end

    it "keeps an empty-string url empty" do
      expect(rendered).to have_link("Revit add-in", href: "", visible: :all)
    end
  end

  describe "#render_help_top_menu_node" do
    it "renders the help menu" do
      expect(helper.render_help_top_menu_node).to be_present
    end

    context "when help is hidden", with_config: { hidden_menu_items: { "top_menu" => ["help"] } } do
      it "still renders the help menu" do
        expect(helper.render_help_top_menu_node).to include("op-app-header--help-menu")
      end

      context "with a forced help link", with_config: { force_help_link: "https://example.com/help" } do
        it "renders nothing" do
          expect(helper.render_help_top_menu_node).to be_blank
        end
      end
    end

    context "with a forced help link", with_config: { force_help_link: "https://example.com/help" } do
      it "links to it with the registered link options" do
        link = Capybara.string(helper.render_help_top_menu_node).find(:link, href: "https://example.com/help")

        expect(link[:target]).to eq("_blank")
      end

      it "does not serve cached markup once help is gone" do
        expect(helper.render_help_top_menu_node).to include("https://example.com/help")
        expect(helper.render_help_top_menu_node(nil)).to be_blank
      end
    end
  end

  describe "#render_quick_add_menu" do
    subject(:rendered) { Capybara.string(helper.render_quick_add_menu) }

    let(:project) { build_stubbed(:project) }

    before { assign(:project, project) }

    context "with the registered items" do
      it "renders a named item with its caption and href" do
        expect(rendered).to have_link("Project", href: "/projects/new?parent_id=#{project.id}", visible: :all)
      end

      it "renders the meeting item and its sub-items" do
        expect(rendered).to have_text(:all, "Meeting")
        expect(rendered).to have_link("One-time", visible: :all)
        expect(rendered).to have_link("Recurring", visible: :all)
      end
    end

    context "with an empty-string url" do
      before { stub_menu(:quick_add_menu, project, menu_item(:new_project, "", caption: "Blank", icon: "project")) }

      it "links to #" do
        expect(rendered).to have_link("Blank", href: "#", visible: :all)
      end
    end

    context "with a url proc that returns nil without a project" do
      before do
        stub_menu(:quick_add_menu, project,
                  menu_item(:new_board, ->(project) { project && [:new, project, :work_package_board] },
                            caption: "Board", icon: "op-boards"))
      end

      it "keeps the project href" do
        expect(rendered).to have_link("Board", href: "/projects/#{project.identifier}/boards/new", visible: :all)
      end
    end
  end
end
