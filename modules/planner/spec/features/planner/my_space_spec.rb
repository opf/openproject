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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe "My space", :js, with_flag: { planner: true } do
  include Components::Autocompleter::NgSelectAutocompleteHelpers

  let!(:status) { create(:default_status) }
  let!(:closed_status) { create(:closed_status) }
  let!(:priority) { create(:default_priority) }
  let!(:wiki_provider) { create(:internal_wiki_provider) }
  let(:team_project) { create(:project, name: "Apollo") }
  let(:user) do
    create(:user, member_with_permissions: { team_project => %i[view_work_packages view_meetings create_meetings] })
  end
  let!(:work_package) { create(:work_package, project: team_project, subject: "Launch plan") }
  let!(:workspace) { Planner::ProjectService.new(user).call.result }

  current_user { user }

  it "opens with its work packages and offers the fixed set of modules" do
    visit project_path(workspace)

    expect(page).to have_current_path(project_work_packages_path(workspace), ignore_query: true)
    find(".main-menu--arrow-left-to-project").click
    within("#main-menu") do
      ["Work packages", "Boards", "Meetings", "Documents", "Wiki"].each { expect(page).to have_link(it) }
      expect(page).to have_no_link("Project home")
      expect(page).to have_no_link("Project settings")
    end
  end

  it "leads to its modules from the user menu" do
    visit home_path
    Components::UserMenu.new.open
    within("#op-app-header--user-menu-list") { click_on "Boards" }

    expect(page).to have_current_path(project_work_package_boards_path(workspace))
  end

  it "only creates basic boards" do
    visit new_project_work_package_board_path(workspace)

    expect(page).to have_no_test_selector("op-tile-block")
    fill_in "Title", with: "Someday"
    click_on "Create"

    expect(page).to have_text("Successful creation.")
    expect(Boards::Grid.find_by(name: "Someday", project: workspace).board_type).to eq(:free)
  end

  it "adds and checks off a to-do on the work package it is about" do
    visit project_work_package_path(team_project, work_package, "todos")
    "[data-qa-tab-id='todos'] .Counter, [data-test-selector='tab-count']"

    page.find_test_selector("planner-add-work-package-todo", wait: 20).click
    fill_in "To-do", with: "Ask Maya"
    page.find_test_selector("planner-add-todo-submit").click

    within_test_selector("planner-work-package-todos") do
      expect(page).to have_link("Ask Maya")
    end
    expect(page).to have_css("[data-qa-tab-id='todos']", text: "1")

    within_test_selector("planner-work-package-todos") do
      page.find_test_selector("planner-toggle").click
      expect(page).to have_css("s", text: "Ask Maya")
    end
    expect(page).to have_no_css("[data-qa-tab-id='todos']", text: "1")
    expect(Planner::TaskLink.find_by(work_package:).task).to be_closed
  end

  it "is the first project offered for a new meeting" do
    visit meetings_path
    page.find_test_selector("add-meeting-button").click
    click_on "One-time"

    within("dialog") do
      find(".ng-select-container", match: :first).click
    end

    expect(page).to have_css(".ng-option", text: "Apollo")
    expect(page.all(".ng-option").map(&:text)).to match([/My space/, /Apollo/])
  end
end
