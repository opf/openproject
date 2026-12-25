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

    within("li", text: "Water plants") { click_on "Do next" }
    expect_order("next", "Call Maya", "Water plants")
    expect_order("backlog", "Book train")

    within("li", text: "Call Maya") { page.find_test_selector("planner-toggle").click }
    expect_order("next", "Water plants")
    click_on "Undo"
    expect_order("next", "Call Maya", "Water plants")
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

    within(row(todos[15])) { click_on "Do next" }
    expect_order("next", "To-do 15")
    expect(scroll_top.call("backlog")).to be > 300
  end
end
