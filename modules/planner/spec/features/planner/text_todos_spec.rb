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

RSpec.describe "To-dos from selected text", :js, with_flag: { planner: true } do
  let!(:status) { create(:default_status) }
  let!(:closed_status) { create(:closed_status) }
  let!(:priority) { create(:default_priority) }
  let(:team_project) { create(:project) }
  let(:user) do
    create(:user, member_with_permissions: {
             team_project => %i[view_work_packages edit_work_packages add_work_package_comments]
           })
  end
  let!(:work_package) do
    create(:work_package, project: team_project, subject: "Launch plan",
                          description: "We need a plan.\n\nThe **launch date** is missing, ask around.")
  end
  let(:description) { ".inline-edit--container.description .read-value--html" }

  current_user { user }

  def select_text(container, text)
    expect(page).to have_css(container, text:, wait: 20)

    page.execute_script(<<~JS, page.find(container), text)
      const [container, text] = arguments;
      const walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT);
      const nodes = [];
      while (walker.nextNode()) nodes.push(walker.currentNode);
      const whole = nodes.map((node) => node.data).join('');
      const start = whole.indexOf(text);
      const range = document.createRange();
      let passed = 0;
      nodes.forEach((node) => {
        const end = passed + node.length;
        if (start >= passed && start < end) range.setStart(node, start - passed);
        if (start + text.length > passed && start + text.length <= end) range.setEnd(node, start + text.length - passed);
        passed = end;
      });
      window.getSelection().removeAllRanges();
      window.getSelection().addRange(range);
    JS
  end

  def create_todo(message)
    page.find_test_selector("planner-create-text-todo").click
    within_test_selector("planner-text-todo-composer") do
      expect(page).to have_no_select
      fill_in "Add a message", with: message
      expect(page).to have_select
      page.find_test_selector("planner-text-todo-save").click
    end
    expect(page).to have_no_test_selector("planner-text-todo-composer")
  end

  def highlighted_texts
    page.evaluate_script("Array.from(CSS.highlights.get('planner-text-todo') || []).map((range) => range.toString())")
  end

  it "creates a to-do from the description and opens it where the text is", :aggregate_failures do
    visit project_work_package_path(team_project, work_package, "activity")
    select_text(description, "launch date is missing")
    create_todo("Ask Maya")

    marker = page.find("#{description} .planner-text-todo-marker")
    expect(marker["aria-label"]).to eq("To-do: launch date is missing")
    expect(marker).to have_css("img.op-avatar")
    expect(highlighted_texts).to eq(["launch date is missing"])

    marker.hover
    within_test_selector("planner-text-todo-preview") do
      expect(page).to have_text("launch date is missing").and have_text("Ask Maya")
    end

    marker.click
    expect(page).to have_no_test_selector("planner-text-todo-preview")
    expect(page).to have_css("#{description} .planner-text-todo-marker[data-open]")
    within_test_selector("planner-text-todo-panel") do
      expect(page).to have_css(".op-uc-container", text: "Ask Maya")
      fill_in "Write a message", with: "She is away until Monday"
      page.find_test_selector("planner-text-todo-send").click
      expect(page).to have_css(".op-uc-container", text: "She is away until Monday")

      page.find_test_selector("planner-text-todo-toggle").click
      expect(page).to have_css("s", text: "launch date is missing")
    end
    expect(page).to have_css("#{description} .planner-text-todo-marker[data-done='true'] > svg")
    expect(highlighted_texts).to be_empty
    expect(page).to have_no_css(".inline-edit--container.description.-active")
    expect(work_package.reload.description).to eq("We need a plan.\n\nThe **launch date** is missing, ask around.")
  end

  it "finds the text again in a comment, coming from My planner", :aggregate_failures do
    journal = work_package.journals.last
    journal.update_column(:notes, "Please check the budget before Friday.")
    visit project_work_package_path(team_project, work_package, "activity")
    comment = "[data-anchor-comment-id='#{journal.id}'] .op-uc-container"
    select_text(comment, "the budget")
    create_todo("Ask finance")
    expect(page).to have_css("#{comment} .planner-text-todo-marker")

    journal.update_column(:notes, "Hello everyone! Please check the budget before Friday.")
    visit planner_path
    click_on "Show in text"

    expect(page).to have_test_selector("planner-text-todo-panel", text: "Ask finance", wait: 20)
    expect(highlighted_texts).to eq(["the budget"])

    within_test_selector("planner-text-todo-panel") do
      page.first("action-menu button").click
      accept_confirm { page.find_test_selector("planner-text-todo-delete").click }
    end
    expect(page).to have_no_test_selector("planner-text-todo-panel")
    expect(page).to have_no_css(".planner-text-todo-marker")
  end
end
