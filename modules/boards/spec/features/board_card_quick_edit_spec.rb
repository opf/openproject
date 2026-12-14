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
require_relative "support/board_page"

RSpec.describe "Changing the type and assignee from a board card", :js do
  let(:task) { create(:type_task) }
  let(:bug) { create(:type_bug) }
  let(:project) do
    create(:project, types: [task, bug], enabled_module_names: %i[work_package_tracking board_view])
  end
  let(:permissions) do
    %i[show_board_views manage_board_views view_work_packages edit_work_packages
       manage_public_queries work_package_assigned]
  end
  let(:role) { create(:project_role, permissions:) }
  let(:user) { create(:user, firstname: "Anna", lastname: "Admin", member_with_roles: { project => role }) }
  let!(:other_user) do
    create(:user, firstname: "Bob", lastname: "Builder", member_with_roles: { project => role })
  end

  let!(:priority) { create(:default_priority) }
  let!(:status) { create(:default_status) }
  let!(:work_package) { create(:work_package, project:, type: task, subject: "Card") }

  let(:board_view) { create(:board_grid_with_query, project:) }
  let(:query) { board_view.contained_queries.first }
  let(:board_page) { Pages::Board.new(board_view) }
  let(:card) { board_page.card_for(work_package) }

  before do
    query.ordered_work_packages.create!(work_package:, position: 0)

    login_as(user)
    board_page.visit!
    board_page.expect_card("List 1", work_package.subject)
  end

  def choose(menu_label, value)
    within(:menu, menu_label) do
      find(:role, "menuitemradio", text: value).click
    end
  end

  it "changes the type" do
    within(card.card_element) { find_test_selector("op-wp-single-card--content-type").click }
    choose(I18n.t("js.work_packages.properties.type"), bug.name)

    board_page.expect_and_dismiss_toaster message: I18n.t("js.notice_successful_update")
    card.expect_type(bug.name)
    expect(work_package.reload.type).to eq bug
  end

  it "assigns, reassigns and unassigns" do
    assignee_label = I18n.t("js.work_packages.properties.assignee")

    within(card.card_element) { find_test_selector("op-wp-single-card--assignee-button").click }
    choose(assignee_label, other_user.name)
    board_page.expect_and_dismiss_toaster message: I18n.t("js.notice_successful_update")
    wait_for { work_package.reload.assigned_to }.to eq other_user

    within(card.card_element) { find_test_selector("op-wp-single-card--assignee-button").click }
    within(:menu, assignee_label) do
      expect(page).to have_selector(:role, "menuitemradio", text: other_user.name, aria: { checked: "true" })
    end
    choose(assignee_label, user.name)
    board_page.expect_and_dismiss_toaster message: I18n.t("js.notice_successful_update")
    wait_for { work_package.reload.assigned_to }.to eq user

    within(card.card_element) { find_test_selector("op-wp-single-card--assignee-button").click }
    choose(assignee_label, I18n.t("js.label_no_value"))
    board_page.expect_and_dismiss_toaster message: I18n.t("js.notice_successful_update")
    wait_for { work_package.reload.assigned_to }.to be_nil
  end

  context "without the permission to edit work packages" do
    let(:permissions) { %i[show_board_views view_work_packages work_package_assigned] }

    it "does not change the type" do
      within(card.card_element) { find_test_selector("op-wp-single-card--content-type").click }

      expect(page).to have_no_selector(:role, "menuitemradio", text: bug.name)
      expect(work_package.reload.type).to eq task
    end
  end
end
