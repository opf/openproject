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

RSpec.describe "Planner views", type: :rails_request do
  let!(:task) { create(:type_task) }
  let!(:role) do
    create(:project_role, permissions: ProjectRole::PERMISSIONS_FOR_PROJECT_CREATOR + %i[view_work_packages])
  end
  let(:user) { create(:user) }
  let(:path) { planner_path }

  current_user { user }

  subject { get path }

  def subjects_in(bucket)
    page.all("[data-test-selector='planner-bucket-#{bucket}'] [data-test-selector='planner-task-subject']").map(&:text)
  end

  context "without the planner flag" do
    it "is not found" do
      subject

      expect(response).to have_http_status(:not_found)
      expect(Project.count).to eq(0)
    end
  end

  context "with the planner flag", with_flag: { planner: true } do
    let(:team_project) { create(:project) }
    let(:place) { ->(task, bucket) { Planner::PlaceTaskService.new(work_package: task).call(to: bucket) } }
    let!(:work_package) do
      create(:work_package, project: Planner::ProjectService.new(user).call.result, type: task,
                            subject: "Book train to the offsite")
    end
    let(:linked) do
      create(:work_package, project: team_project, type: create(:type_bug), subject: "Branch tracking via GitLab webhook")
    end
    let!(:linked_task) do
      create(:work_package, project: Planner::ProjectService.new(user).call.result, type: task,
                            subject: "Write down questions")
    end

    before do
      create(:member, project: team_project, principal: user,
                      roles: [create(:project_role, permissions: %i[view_work_packages])])
      Planner::TaskLink.create!(user:, task: linked_task, work_package: linked)
    end

    it "shows the notes of to-dos as plain text" do
      WorkPackage.where.not(id: work_package.id).update_all(description: nil)
      WorkPackage.where(id: work_package.id).update_all(description: "**Window seat**, facing\n\nforward")

      subject

      expect(page).to have_test_selector("planner-task-notes", count: 1)
      expect(page.find("[data-test-selector='planner-todo']", text: "Book train to the offsite"))
        .to have_test_selector("planner-task-notes", exact_text: "Window seat, facing forward", normalize_ws: true)
    end

    it "shows the work package a to-do is about below it, with its type, id and status" do
      subject

      expect(page).to have_test_selector("planner-linked-work-package", count: 1)
      row = page.find("[data-test-selector='planner-todo']", text: "Write down questions")
      [linked.subject, linked.formatted_id, linked.type.name.upcase, linked.status.name].each do |text|
        expect(row).to have_test_selector("planner-linked-work-package", text:)
      end
      expect(row).to have_css(".op-status-label.__hl_background.__hl_status_#{linked.status.id}")
    end

    it "lists what is planned by due date, and shows what is overdue in red", :aggregate_failures do
      get planner_view_path("planned")
      expect(page).to have_test_selector("planner-planned-empty")

      work_package.update_columns(due_date: user.today)
      linked_task.update_columns(due_date: user.today - 1)
      linked.update_columns(due_date: user.today - 1)

      get planner_view_path("planned")
      rows = page.all("[data-test-selector='planner-planned-todo']")
      expect(rows.map(&:text)).to match([/Write down questions.*Overdue: /m, /Book train.*Planned: /m])
      expect(rows.first).to have_css("a.color-fg-danger", text: "Write down questions")
      expect(rows.last).to have_no_css(".color-fg-danger")

      get planner_path
      expect(subjects_in("backlog")).to contain_exactly("Write down questions", "Book train to the offsite")
    end

    it "does not repeat the name of a to-do named after its work package" do
      linked_task.update_column(:subject, linked.subject)

      subject

      expect(page).to have_text(linked.subject, count: 1)
    end

    context "with a /meeting task" do
      let(:colleague) do
        create(:user, login: "sakura", member_with_permissions: { team_project => %i[view_meetings] })
      end
      let!(:meeting_task) do
        create(:work_package, project: Planner::ProjectService.new(user).call.result, type: task,
                              subject: "Set up a /meeting with @#{colleague.login} about wiki permissions")
      end

      it "offers to create the meeting, prefilled" do
        subject

        link = page.find("[data-test-selector='planner-create-meeting']")
        expect(link[:href]).to include("title=Wiki+permissions").and include("participant_ids%5B%5D=#{colleague.id}")
        expect(link["data-controller"]).to eq("async-dialog")
      end
    end

    it "lists the open to-dos, the newest on top of the backlog" do
      subject

      expect(subjects_in("backlog"))
        .to eq(["Write down questions", "Book train to the offsite"])
      expect(page).to have_test_selector("planner-bucket-backlog", text: "2 to-dos")
      expect(page).to have_test_selector("planner-bucket-next", text: "0 to-dos")
      expect(page).to have_test_selector("planner-do-next", count: 2)
    end

    it "lists what is next in the order it was picked, and no closed ones" do
      closed = create(:work_package, project: work_package.project, type: task, subject: "Water plants",
                                     status: create(:closed_status))
      [work_package, closed, linked_task].each { place.call(it, "next") }

      subject

      expect(subjects_in("next")).to eq(["Book train to the offsite", "Write down questions"])
      expect(page).to have_no_text("Water plants")
      expect(page).to have_no_test_selector("planner-do-next")
      expect(page).to have_css("form[action='#{move_planner_task_path(work_package, to: 'backlog')}']", visible: :all)
    end

    it "lets to-dos be dragged between the buckets" do
      subject

      expect(page).to have_css("[data-controller='sortable-lists'][data-test-selector='planner-open-todos']")
      expect(page).to have_css("[data-controller='sortable-lists--list'][data-sortable-lists--list-id-value='next']")
      expect(page).to have_css("[data-controller='sortable-lists--scrollable']", count: 2)
      expect(page).to have_css("[data-sortable-lists--item-id-value='#{work_package.id}'] .DragHandle")
    end

    it "adds to-dos in both buckets, and through a dialog from the header" do
      subject

      expect(page).to have_css("a[data-controller='async-dialog'][href='#{new_dialog_planner_tasks_path}']")
      %w[backlog next].each do |bucket|
        link = page.find("[data-test-selector='planner-add-todo-#{bucket}']")
        expect(link[:href]).to eq(planner_path(adding: bucket))
        expect(link["data-turbo-stream"]).to eq("true")
      end
      expect(page).to have_no_css("[data-test-selector^='planner-todo-input-']")
    end

    context "when adding to what is next" do
      let(:path) { planner_path(adding: :next) }

      it "shows an input row instead of the link" do
        subject

        expect(page).to have_css("[data-test-selector='planner-todo-input-next'] input[autofocus]")
        expect(page).to have_field("task[bucket]", type: :hidden, with: "next")
        expect(page).to have_no_test_selector("planner-add-todo-next")
        expect(page).to have_test_selector("planner-add-todo-backlog")
        expect(page).to have_link("Cancel", href: planner_path)
      end

      it "refreshes the view in place when asked for a Turbo Stream" do
        get path, headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response.body).to include('target="planner-open-todos-component"')
        expect(response.body).to include("planner-todo-input-next")
      end
    end

    context "on Completed" do
      let(:path) { planner_view_path(:completed) }

      before { work_package.update_columns(status_id: create(:closed_status).id, updated_at: 1.day.ago) }

      it "shows the tasks completed in the last days, by day" do
        subject

        expect(page).to have_test_selector("planner-completed-day", text: "Yesterday")
        expect(page).to have_test_selector("planner-completed-task", text: "Book train to the offsite")
      end
    end

    describe "the menu" do
      it "lists the open and the completed to-dos" do
        get planner_menu_path(current_href: planner_view_path(:completed))

        expect(page).to have_link("Open", href: planner_path)
        expect(page).to have_link("Completed", href: planner_view_path(:completed))
      end
    end
  end
end
