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

RSpec.describe "Open to-dos", :js, with_flag: { planner: true } do
  let!(:status) { create(:default_status) }
  let!(:closed_status) { create(:closed_status) }
  let!(:priority) { create(:default_priority) }
  let(:user) { create(:user) }
  let(:project) { Planner::ProjectService.new(user).call.result }

  current_user { user }

  def add(subject, bucket: nil)
    Planner::CreateTaskService.new(user:, project:).call(subject:, bucket:).result
  end

  def expect_order(bucket, *subjects)
    within_test_selector("planner-bucket-#{bucket}") do
      expect(page).to have_test_selector("planner-task-subject", count: subjects.size)
      wait_for { page.all("[data-test-selector='planner-task-subject']").map(&:text) }.to eq(subjects)
    end
  end

  def row(todo) = page.find("#planner-todo-#{todo.id}")

  it "collects in the backlog and picks what to do next" do
    visit planner_path

    page.find_test_selector("planner-add-todo-backlog").click
    ["Water plants", "Book train"].each do |subject|
      expect(page).to have_field("New to-do", with: "")
      fill_in "New to-do", with: subject
      click_on "Add", exact: true
      expect(page).to have_test_selector("planner-task-subject", text: subject)
    end
    expect_order("backlog", "Book train", "Water plants")
    click_on "Cancel"
    expect(page).to have_no_field("New to-do")

    page.find_test_selector("planner-add-todo-next").click
    within_test_selector("planner-todo-input-next") do
      fill_in "New to-do", with: "Call Maya"
      click_on "Add", exact: true
    end
    expect_order("next", "Call Maya")
    click_on "Cancel"
    expect(page).to have_no_field("New to-do")

    within("li", text: "Water plants") { page.find_test_selector("planner-do-next").click }
    expect_order("next", "Call Maya", "Water plants")
    expect_order("backlog", "Book train")

    within("li", text: "Call Maya") { page.find_test_selector("planner-toggle").click }
    expect_order("next", "Water plants")
    click_on "Undo"
    expect_order("next", "Call Maya", "Water plants")
  end

  it "edits the details of a to-do", :aggregate_failures do
    todo = add("Book train")
    visit planner_path

    click_on "Book train"
    within("#planner-edit-todo-dialog") do
      expect(page).to have_field("To-do", with: "Book train")
      fill_in "To-do", with: "Book the train"
      { "Due date" => 1.week.ago, "Reminder date" => 1.week.from_now }.each do |label, date|
        page.execute_script(<<~JS, page.find_field(label, exact: true), date.to_date.iso8601)
          arguments[0].value = arguments[1];
          arguments[0].dispatchEvent(new Event("input", { bubbles: true }));
          arguments[0].dispatchEvent(new Event("change", { bubbles: true }));
        JS
      end
      page.find_test_selector("planner-edit-todo-submit").click
    end

    expect(page).to have_no_css("#planner-edit-todo-dialog")
    within("[data-test-selector='planner-bucket-deferred'] #planner-todo-#{todo.id}") do
      expect(page).to have_test_selector("planner-task-date", text: "Overdue: ")
      expect(page).to have_test_selector("planner-task-reminder", text: "Reminder: ")
    end
    expect(todo.reload).to have_attributes(subject: "Book the train", due_date: 1.week.ago.to_date)
  end

  describe "in the dialog" do
    def dialog = page.find_by_id("planner-edit-todo-dialog")

    def editor
      dialog.find(".planner-message-field--editor").shadow_root
            .find("[contenteditable='true'][aria-label='Description']", wait: 20)
    end

    it "is ticked off and reopened at once, without losing what was typed", :aggregate_failures do
      todo = add("Book train")
      visit planner_path
      click_on "Book train"
      within(dialog) do
        fill_in "To-do", with: "Book the train"
        page.find_test_selector("planner-dialog-toggle").click
        expect(page).to have_test_selector("planner-todo-status", text: "Closed")
        expect(todo.reload).to be_closed

        page.find_test_selector("planner-dialog-toggle").click
        expect(page).to have_test_selector("planner-todo-status", text: "Open")
        expect(page).to have_field("To-do", with: "Book the train")
        page.find_test_selector("planner-edit-todo-submit").click
      end

      expect(page).to have_no_css("#planner-edit-todo-dialog")
      expect(todo.reload).to have_attributes(subject: "Book the train", closed?: false)
    end

    it "has a description that links and creates work packages", :aggregate_failures do
      team = create(:project, member_with_permissions: { user => %i[view_work_packages add_work_packages] })
      venue = create(:work_package, project: team, subject: "Book the venue")
      todo = add("Book train")
      todo.update_column(:description, "After ###{venue.id}, or<br>**soon**")
      visit planner_path
      click_on "Book train"
      expect(editor).to have_text("Book the venue", wait: 20)

      page.find_test_selector("planner-edit-todo-submit").click
      expect(page).to have_no_css("#planner-edit-todo-dialog")
      expect(todo.reload.description).to eq("After ###{venue.id}, or<br>**soon**")

      click_on "Book train"
      editor.send_keys(%i[control end], " today ")
      wait_for_network_idle
      editor.send_keys("/create")
      dialog.find(".planner-message-field--editor").shadow_root
            .find("[role='option']", text: "Create new work package", wait: 20).click
      expect(page).to have_css("[data-testid='create-wp-modal']", wait: 20)
      page.send_keys(:escape)
      expect(page).to have_no_css("[data-testid='create-wp-modal']")
      expect(page).to have_css("#planner-edit-todo-dialog")

      editor.send_keys(%i[control end], "/create")
      dialog.find(".planner-message-field--editor").shadow_root
            .find("[role='option']", text: "Create new work package", wait: 20).click
      within("#planner-edit-todo-dialog [data-testid='create-wp-modal']", wait: 20) do
        fill_in "Subject", with: "Ask the venue"
        page.find("[role='combobox']").send_keys(team.name)
        page.find("[role='treeitem']", text: team.name, wait: 20).click
        click_on "Create"
      end
      expect(page).to have_no_css("[data-testid='create-wp-modal']", wait: 20)
      created = WorkPackage.find_by!(subject: "Ask the venue")

      page.find_test_selector("planner-edit-todo-submit").click
      expect(page).to have_no_css("#planner-edit-todo-dialog")
      expect(todo.reload.description).to match(/After ###{venue.id}, or.*\*\*soon today\*\* #+#{created.id}/m)
    end
  end

  it "defers to-dos until a later day", :aggregate_failures do
    todos = %w[Alpha Beta].map { add(it, bucket: "next") }
    visit planner_path
    expect(page).to have_test_selector("planner-deferred-empty")

    within(row(todos.first)) { page.find("action-menu").click_button }
    page.find_test_selector("planner-defer-pick").click
    within("#planner-defer-dialog") do
      expect(page).to have_field("Not before")
      page.execute_script(<<~JS, page.find_field("Not before"), 10.days.from_now.to_date.iso8601)
        arguments[0].value = arguments[1];
        arguments[0].dispatchEvent(new Event("input", { bubbles: true }));
        arguments[0].dispatchEvent(new Event("change", { bubbles: true }));
      JS
      page.find_test_selector("planner-defer-submit").click
    end
    expect(page).to have_no_css("#planner-defer-dialog")
    expect_order("deferred", "Alpha")
    wait_for { Planner::Placement.of(todos.first).deferred_until }.to eq(10.days.from_now.to_date)

    within(row(todos.last)) { page.find("action-menu").click_button }
    page.find_test_selector("planner-defer-tomorrow").click
    expect_order("deferred", "Beta", "Alpha")

    within(row(todos.last)) { page.find_test_selector("planner-do-next").click }
    expect_order("next", "Beta")
    expect_order("deferred", "Alpha")
  end

  it "moves deferred to-dos out by drag and drop, but not in", :selenium do
    planned = add("Planned", bucket: "next")
    deferred = add("Deferred")
    Planner::Placement.of(deferred).defer_until(1.week.from_now.to_date)
    Planner::Placement.of(add("Later")).defer_until(2.weeks.from_now.to_date)
    visit planner_path

    perform_native_drag(source: row(deferred).find(".DragHandle"), target: row(planned), offset_y: 12, dwell: true)
    expect_order("next", "Planned", "Deferred")
    expect_order("deferred", "Later")
    wait_for { Planner::Placement.of(deferred).bucket }.to eq("next")
  end

  it "moves to-dos between and within the buckets by drag and drop", :selenium do
    todos = %w[Alpha Beta].map { add(it) }
    first, last = %w[First Last].map { add(it, bucket: "next") }
    visit planner_path

    perform_native_drag(source: row(todos.first).find(".DragHandle"), target: row(first), offset_y: 12, dwell: true)
    expect_order("next", "First", "Alpha", "Last")
    expect_order("backlog", "Beta")
    wait_for { Planner::Placement.of(todos.first).bucket }.to eq("next")

    perform_native_drag(source: row(last).find(".DragHandle"), target: row(first), offset_y: -12, dwell: true)
    expect_order("next", "Last", "First", "Alpha")

    page.refresh
    expect_order("next", "Last", "First", "Alpha")
  end

  it "scrolls each bucket on its own, and keeps its place while to-dos move" do
    todos = Array.new(30) { add("To-do #{it}") }
    visit planner_path
    scroll_top = ->(bucket) { page.evaluate_script("document.getElementById('planner-bucket-#{bucket}').scrollTop") }

    page.execute_script("document.getElementById('planner-bucket-backlog').scrollTop = 400")
    expect(scroll_top.call("backlog")).to eq(400)
    expect(scroll_top.call("next")).to eq(0)
    expect(page.evaluate_script("document.getElementById('content-body').scrollTop")).to eq(0)

    within(row(todos[15])) { page.find_test_selector("planner-do-next").click }
    expect_order("next", "To-do 15")
    expect(scroll_top.call("backlog")).to be > 200
  end
end
