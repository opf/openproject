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
require_relative "support/board_index_page"
require_relative "support/board_page"

RSpec.describe "Work Package boards spec",
               :js do
  let(:user) do
    create(:user,
           member_with_roles: { project => role })
  end
  let(:project) { create(:project, enabled_module_names: %i[work_package_tracking board_view]) }
  let(:permissions) { %i[show_board_views manage_board_views add_work_packages view_work_packages manage_public_queries] }
  let(:role) { create(:project_role, permissions:) }
  let(:admin) { create(:admin) }
  let!(:priority) { create(:default_priority) }
  let!(:status) { create(:default_status) }
  let(:board_index) { Pages::BoardIndex.new(project) }
  let!(:board_view) { create(:board_grid_with_query, name: "My board", project:) }
  let(:project_html_title) { Components::HtmlTitle.new project }
  let(:destroy_modal) { Components::WorkPackages::DestroyModal.new }

  before do
    project
    login_as(user)
    project
    login_as(admin)
  end

  it "opens the work package context menu on a card and returns focus to the card on Escape" do
    board_index.visit!
    board_page = board_index.open_board board_view
    board_page.expect_query "List 1", editable: true
    board_page.add_card "List 1", "Task 1"
    board_page.expect_and_dismiss_toaster message: I18n.t(:notice_successful_create)
    wp = WorkPackage.last
    context_menu = Components::WorkPackages::ContextMenu.new

    page.find(".op-wp-single-card-#{wp.id} span", text: "Task 1", match: :first).right_click

    context_menu.expect_open
    expect(page).to have_selector(:menuitem, "Open details view", focused: true)

    context_menu.press_escape
    context_menu.expect_closed
    expect(page).to have_css(".op-wp-single-card-#{wp.id}", focused: true)
  end

  it "navigates from boards to the WP full view and back" do
    board_index.visit!

    # Add a new WP on the board
    board_page = board_index.open_board board_view
    board_page.expect_query "List 1", editable: true
    board_page.add_card "List 1", "Task 1"
    board_page.expect_toast message: I18n.t(:notice_successful_create)

    wp = WorkPackage.last
    expect(wp.subject).to eq "Task 1"
    # Double click leads to the full view
    page
      .find_test_selector("op-wp-single-card--content-type")
      .double_click

    expect(page).to have_current_path project_work_package_path(project, wp, "activity")

    # Click back goes back to the board
    page.go_back
    expect(page).to have_current_path project_work_package_board_path(project, board_view)

    wait_for_network_idle

    # Open the details page with the info icon
    card = board_page.card_for(wp)
    split_view = card.open_details_view
    split_view.expect_subject

    expect(page).to have_current_path /details\/#{wp.display_id}/
    card.expect_selected
    split_view.close

    expect(page).to have_current_path /boards\/#{board_view.id}$/

    # Add a second card, focus on that
    board_page.add_card "List 1", "Foobar"
    board_page.expect_toast message: I18n.t(:notice_successful_create)

    wp = WorkPackage.last
    expect(wp.subject).to eq "Foobar"
    card = board_page.card_for(wp)

    # Click on the card again
    card.open_details_view
    expect(page).to have_current_path /details\/#{wp.display_id}/
  end

  shared_examples "navigation from the overview page to the boards page" do
    it "navigates correctly the path from overview page to the boards page" do
      visit project_path(project)

      find(:button, accessible_name: "Open Boards sub-menu", wait: 10).click

      subitem = find(:role, "group", accessible_name: "Submenu", wait: 10).find_link("My board")
      # Ends with boards due to lazy route
      expect(subitem[:href]).to end_with project_work_package_board_path(project, board_view.id)

      subitem.click

      board_page = Pages::Board.new board_view
      board_page.expect_query "List 1", editable: true
      board_page.add_card "List 1", "Task 1"
    end
  end

  # The polling interval is only lowered as the sidemenu relies on Angular's change
  # detection to be updated. This is a bug.
  # In reality, it does not really matter as the user will always move the mouse or do
  # a similar action.
  context "with a lowered polling interval", with_settings: { notifications_polling_interval: 1_000 } do
    it_behaves_like "navigation from the overview page to the boards page"
  end

  it "navigates from boards to the WP details view then go to full view then go back (see #33747)" do
    board_index.visit!

    # Add a new WP on the board
    board_page = board_index.open_board board_view

    board_page.expect_query "List 1", editable: true
    board_page.add_card "List 1", "Task 1"
    board_page.expect_toast message: I18n.t(:notice_successful_create)

    wp = WorkPackage.last
    expect(wp.subject).to eq "Task 1"
    # Open the details page with the info icon
    card = board_page.card_for(wp)
    split_view = card.open_details_view
    split_view.expect_subject
    split_view.switch_to_tab tab: :relations
    expect(page).to have_current_path /details\/#{wp.display_id}\/relations/

    # Go to full view of WP
    full_view = split_view.switch_to_fullscreen
    full_view.expect_tab "Relations"

    # Go back to details view with selected tab
    full_view.go_back
    split_view.expect_subject

    expect(page).to have_current_path /details\/#{wp.display_id}\/relations/
    split_view.expect_tab "Relations"
  end

  it "navigates to the details view and reloads (see #49678)" do
    board_index.visit!

    # Add a new WP on the board
    board_page = board_index.open_board board_view

    board_page.expect_query "List 1", editable: true
    board_page.add_card "List 1", "Task 1"
    board_page.expect_toast message: I18n.t(:notice_successful_create)

    wp = WorkPackage.last
    expect(wp.subject).to eq "Task 1"
    # Open the details page with the info icon
    card = board_page.card_for(wp)
    split_view = card.open_details_view
    split_view.expect_subject

    page.driver.refresh

    split_view.ensure_page_loaded
    split_view.expect_subject
  end

  it "navigates to boards after deleting WP(see #33756)" do
    board_index.visit!

    # Add a new WP on the board
    board_page = board_index.open_board board_view

    wait_for_network_idle

    board_page.expect_query "List 1", editable: true
    board_page.add_card "List 1", "Task 1"
    board_page.expect_toast message: I18n.t(:notice_successful_create)
    wp = WorkPackage.last
    expect(wp.subject).to eq "Task 1"

    # Open the details page with the info icon
    card = board_page.card_for(wp)
    split_view = card.open_details_view
    split_view.expect_subject

    # Go to full view of WP
    split_view.switch_to_fullscreen
    split_view.wait_for_activity_tab
    split_view.select_from_context_menu("Delete")

    # Delete the WP
    destroy_modal.expect_listed(wp)
    destroy_modal.confirm_deletion

    wait_for_network_idle

    expect(page).to have_current_path "/projects/#{project.identifier}/work_packages"
  end

  # Only classic identifiers can be lowercase and thus equal the boards route segment.
  context "with a project identified as 'boards' (Regression #29754)",
          with_settings: { work_packages_identifier: "classic", notifications_polling_interval: 1_000 } do
    let(:project) { create(:project, identifier: "boards", enabled_module_names: %i[work_package_tracking board_view]) }

    it_behaves_like "navigation from the overview page to the boards page"
  end
end
