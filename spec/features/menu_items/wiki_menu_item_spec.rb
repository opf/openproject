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
require "features/page_objects/notification"
require "features/work_packages/shared_contexts"
require "features/work_packages/work_packages_page"

RSpec.describe "Wiki menu items", :js do
  let(:user) { create(:user, member_with_permissions: { project => %i[view_wiki_pages manage_wiki] }) }
  let(:project) { create(:project, :with_internal_wiki).reload }
  let(:wiki) { project.wiki }
  let(:parent_menu) { wiki.wiki_menu_items.find_by(name: "wiki") }
  let(:wiki_page) { create(:wiki_page, wiki:) }
  let(:other_wiki_page) do
    create(:wiki_page, wiki:, title: "Other page").tap do |page|
      MenuItems::WikiMenuItem.create!(navigatable_id: page.wiki.id,
                                      title: page.title,
                                      name: page.slug)
    end
  end
  let(:another_wiki_page) do
    create(:wiki_page, wiki:)
  end

  before do
    login_as(user)
  end

  context "with identical names" do
    # Create two items with identical slugs (one with space, which is removed)
    let(:item1) do
      MenuItems::WikiMenuItem.new(navigatable_id: wiki.id,
                                  parent: nil, title: "Item 1", name: "slug ")
    end
    let(:item2) do
      MenuItems::WikiMenuItem.new(navigatable_id: wiki.id,
                                  parent: nil, title: "Item 2", name: "slug")
    end

    it "one is invalid and deleted during visit" do
      expect(wiki.wiki_menu_items.count).to eq(1)

      item1.save!
      item2.save!
      wiki.wiki_menu_items.reload
      expect(wiki.wiki_menu_items.count).to eq(3)

      visit project_wiki_path(project, project.wiki)

      wiki.wiki_menu_items.reload
      expect(wiki.wiki_menu_items.count).to eq(2)
      expect(wiki.wiki_menu_items.pluck(:name).sort).to eq(%w(slug wiki))
    end
  end

  it "allows managing the menu item of a wiki page", :js do
    other_wiki_page
    another_wiki_page

    visit project_wiki_path(project, wiki_page)

    # creating the menu item with the pages name for the menu item
    page.find_test_selector("wiki-more-dropdown-menu").click
    wait_for_turbo do
      page.find_test_selector("wiki-configure-menu-action-menu-item").click
    end

    choose "Show as menu item in project navigation"

    wait_for_turbo { click_link_or_button "Save" }

    within("#menu-sidebar section") do
      expect(page).to have_link(wiki_page.title, exact: true)
    end

    find(:button, accessible_name: "Go back one menu level").click

    within(:navigation, "Side Menu") do
      expect(page).to have_link(wiki_page.title)
    end

    # clicking the menu item leads to the page
    find(".wiki-menu--main-item", text: wiki_page.title).click
    expect(page)
      .to have_current_path(project_wiki_path(project, wiki_page))

    # modifying the menu item to a different name

    page.find_test_selector("wiki-more-dropdown-menu").click
    wait_for_turbo do
      page.find_test_selector("wiki-configure-menu-action-menu-item").click
    end

    fill_in "Name of menu item", with: "Custom page name"

    wait_for_turbo { click_link_or_button "Save" }

    # the custom name is used as the main heading
    within("#menu-sidebar section") do
      expect(page).to have_link("Custom page name", exact: true)
    end

    # the item is visible on top level
    visit(project_wiki_path(project, wiki_page))
    find(:button, accessible_name: "Go back one menu level").click

    within(:navigation, "Side Menu") do
      expect(page).to have_link("Custom page name")
    end

    # deleting the page will remove the menu item
    visit project_wiki_path(project, wiki_page)

    page.find_test_selector("wiki-more-dropdown-menu").click
    accept_alert do
      page.find_test_selector("wiki-delete-action-menu-item").click
    end

    within "#menu-sidebar" do
      expect(page).to have_no_text("Custom page name")
    end

    # removing the menu item which is also the last wiki menu item
    # removing the default wiki menu item programmatically first
    MenuItems::WikiMenuItem.where(navigatable_id: project.wiki.id, name: "wiki").delete_all
    visit project_wiki_path(project, other_wiki_page)

    page.find_test_selector("wiki-more-dropdown-menu").click
    page.find_test_selector("wiki-configure-menu-action-menu-item").click

    choose "Do not show this wikipage in project navigation"

    click_link_or_button "Save"

    wait_for_network_idle

    # Because it is the last wiki menu item, the user is prompted to select another menu item
    select another_wiki_page.title, from: "main-menu-item-select"

    click_link_or_button "Save"

    wait_for_network_idle

    expect(page).to have_css("#menu-sidebar section a", exact_text: another_wiki_page.title, visible: :all)
    expect(page).to have_no_css("#menu-sidebar section a", exact_text: other_wiki_page.title, visible: :all)
  end
end
