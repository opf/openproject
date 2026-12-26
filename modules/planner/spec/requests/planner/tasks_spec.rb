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

RSpec.describe "Planner tasks", :skip_csrf, type: :rails_request do
  let!(:task_type) { create(:type_task) }
  let!(:status) { create(:default_status) }
  let!(:priority) { create(:default_priority) }
  let!(:closed_status) { create(:closed_status) }
  let!(:role) do
    create(:project_role,
           permissions: ProjectRole::PERMISSIONS_FOR_PROJECT_CREATOR +
             %i[view_work_packages add_work_packages edit_work_packages delete_work_packages
                manage_work_package_relations])
  end
  let!(:workflow) { create(:status_transition, type: task_type, role:, old_status: status, new_status: closed_status) }
  let(:user) { create(:user) }
  let(:planner_project) { Planner::ProjectService.new(user).call.result }
  let(:params) { { task: { subject: "Book train to the offsite", bucket: "next" } } }
  let(:bucket_of) { ->(task) { Planner::Placement.of(task).bucket } }

  current_user { user }

  subject { post planner_tasks_path, params: }

  context "with the planner flag", with_flag: { planner: true } do
    it "adds the to-do to the given bucket and goes back to the list" do
      expect { subject }.to change(WorkPackage, :count).by(1)
      expect(response).to redirect_to(planner_path)
      expect(response).to have_http_status(:see_other)

      follow_redirect!
      expect(page).to have_test_selector("planner-bucket-next", text: "Book train to the offsite")
    end

    context "when the user's role in My space cannot edit work packages" do
      before do
        role = Member.find_by(project: planner_project, principal: user).roles.first
        Planner::BuiltIn.unlock { role.remove_permission!(:edit_work_packages) }
      end

      it "is forbidden" do
        expect { subject }.not_to change(WorkPackage, :count)
        expect(response).to have_http_status(:forbidden)
      end
    end

    describe "the Add to-do dialog" do
      let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

      it "asks for a text, a work package and notes" do
        get(new_dialog_planner_tasks_path, headers:)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include(Planner::AddTodoDialogComponent::DIALOG_ID)
        expect(response.body).to include("planner--description-editor")
        expect(response.body).not_to include("task[date]")
      end

      it "closes once the to-do is added" do
        post(planner_tasks_path,
             params: { task: { subject: "Book train", description: "Window seat" } },
             headers:)

        expect(WorkPackage.last).to have_attributes(due_date: nil, description: "Window seat")
        expect(bucket_of.call(WorkPackage.last)).to eq("backlog")
        expect(response.body).to include(%(action="closeDialog" target="#{Planner::AddTodoDialogComponent::DIALOG_ID}"))
      end
    end

    describe "a to-do about a work package" do
      let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }
      let(:team_project) { create(:project) }
      let(:work_package) { create(:work_package, project: team_project, subject: "Contact sponsoring partners") }

      before do
        create(:member, project: team_project, principal: user,
                        roles: [create(:project_role, permissions: %i[view_work_packages])])
      end

      it "offers to search open work packages outside My space, below the to-do's text" do
        get(new_dialog_planner_tasks_path, headers:)

        expect(response).to have_http_status(:ok)
        body = response.body
        expect(body.index('name="task[subject]"')).to be < body.index("planner-work-package-autocompleter")
        expect(body.index("planner-work-package-autocompleter")).to be < body.index("planner--description-editor")
        filters = JSON.parse(CGI.unescapeHTML(body[/data-filters="([^"]*)"/, 1]))
        my_work = Planner::ProjectService.new(user).call.result
        expect(filters).to contain_exactly({ "name" => "status", "operator" => "o", "values" => [] },
                                           { "name" => "project", "operator" => "!", "values" => [my_work.id.to_s] })
      end

      it "adds the picked work package itself when the to-do's text is left empty" do
        post(planner_tasks_path,
             params: { task: { subject: "", work_package_id: work_package.id } },
             headers:)

        expect(WorkPackage.last.subject).to eq(work_package.subject)
        expect(response.body).to include(%(action="closeDialog" target="#{Planner::AddTodoDialogComponent::DIALOG_ID}"))
        expect(response.body).to include("Added to your backlog.")
      end

      it "attaches the to-do to the picked work package" do
        post(planner_tasks_path,
             params: { task: { subject: "Ask Maya", work_package_id: work_package.id } },
             headers:)

        expect(WorkPackage.last.subject).to eq("Ask Maya")
        expect(Planner::TaskLink.last).to have_attributes(task: WorkPackage.last, work_package:)
        expect(Planner::TaskLink.where(user:, task: WorkPackage.last, work_package:)).to exist
      end

      it "adds a plain to-do when no work package is picked" do
        post(planner_tasks_path, params: { task: { subject: "Book train", work_package_id: "" } }, headers:)

        expect(WorkPackage.last.subject).to eq("Book train")
        expect(response.body).to include(%(action="closeDialog" target="#{Planner::AddTodoDialogComponent::DIALOG_ID}"))
      end

      it "refuses a work package the user cannot see" do
        hidden = create(:work_package)

        expect do
          post(planner_tasks_path, params: { task: { work_package_id: hidden.id } }, headers:)
        end.not_to change(WorkPackage, :count)
        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.body).to include("Pick a work package you can see.")
      end
    end

    context "when adding in place" do
      let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

      it "keeps the bucket's input row open" do
        expect { post(planner_tasks_path, params: params.merge(adding: "next"), headers:) }.to change(WorkPackage, :count).by(1)

        expect(response.body).to include('target="planner-open-todos-component"')
        expect(response.body).to include("planner-todo-input-next")
      end
    end

    context "with a blank subject" do
      let(:params) { { task: { subject: "", bucket: "next" } } }

      it "shows the error" do
        expect { subject }.not_to change(WorkPackage, :count)
        expect(flash[:error]).to be_present
      end
    end
  end

  describe "the details of a to-do", with_flag: { planner: true } do
    let(:task) { Planner::CreateTaskService.new(user:, project: planner_project).call(subject: "Book train").result }
    let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }
    let(:reminders) { task.reminders.upcoming_and_visible_to(user) }

    def save(**changes)
      details = { subject: task.subject, description: "", due_date: "", remind_at_date: "", remind_at_time: "09:00" }
      patch(details_planner_task_path(task), params: { task: details.merge(changes) }, headers:)
    end

    it "are a description, a due date and a reminder, all of which can be removed again", :aggregate_failures do
      saturday = user.today.next_occurring(:saturday)
      save(subject: "Book the train", description: "Window seat", due_date: saturday.iso8601,
           remind_at_date: 1.week.from_now.to_date.iso8601, remind_at_time: "10:30")

      expect(response.body).to include(%(action="closeDialog" target="#{Planner::EditTodoDialogComponent::DIALOG_ID}"))
      expect(task.reload).to have_attributes(subject: "Book the train", description: "Window seat",
                                             start_date: nil, due_date: saturday)
      expect(reminders.sole.remind_at.in_time_zone(user.time_zone).strftime("%H:%M")).to eq("10:30")

      get(edit_dialog_planner_task_path(task), headers:)
      ["Book the train", "Window seat", saturday.iso8601, "10:30"].each { expect(response.body).to include(it) }

      save(remind_at_date: 2.weeks.from_now.to_date.iso8601)
      expect(task.reload).to have_attributes(description: "", due_date: nil)
      expect(reminders.sole.remind_at.to_date).to eq(2.weeks.from_now.to_date)

      save
      expect(reminders).to be_empty
    end

    it "are saved all or not at all", :aggregate_failures do
      save(subject: "Changed", remind_at_date: 1.week.ago.to_date.iso8601)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(task.reload.subject).to eq("Book train")
    end

    it "can be given right away", :aggregate_failures do
      date = 1.week.from_now.to_date.iso8601
      post(planner_tasks_path, params: { task: { subject: "Pack", due_date: date, remind_at_date: date } }, headers:)
      expect(WorkPackage.last).to have_attributes(subject: "Pack", due_date: Date.parse(date))
      expect(WorkPackage.last.reminders.count).to eq(1)

      expect do
        post(planner_tasks_path, params: { task: { subject: "Pack", remind_at_date: 1.week.ago.to_date.iso8601 } }, headers:)
      end.not_to change(WorkPackage, :count)
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "do not include comments, not even for administrators", :aggregate_failures do
      [user, user.tap { it.update!(admin: true) }].each do |writer|
        expect(writer).not_to be_allowed_in_work_package(:add_work_package_comments, task)
        call = AddWorkPackageNoteService.new(user: writer, work_package: task).call("A comment", send_notifications: false)
        expect(call).to be_failure
        expect(WorkPackages::UpdateService.new(user: writer, model: task).call(journal_notes: "A comment")).to be_failure
        task.reload
      end
    end

    it "put it among the deferred ones until it reminded", :aggregate_failures do
      open_todos = -> { Planner::OpenTodos.new(user:, project: task.project) }
      bucket = ->(name) { open_todos.call.buckets.find { it.name == name }.work_packages }
      date = 1.week.from_now.to_date
      save(remind_at_date: date.iso8601)
      expect(open_todos.call.deferred).to eq([task])
      expect(bucket.call("backlog")).to be_empty

      patch(defer_planner_task_path(task, date: date + 1), headers:)
      expect(reminders.sole.remind_at.to_date).to eq(date + 1)

      travel_to(date + 1.day + 12.hours) do
        expect(open_todos.call.deferred).to eq([task])
        ReminderNotification.create!(reminder: reminders.sole, notification: create(:notification, recipient: user))
        expect(open_todos.call.deferred).to be_empty
        expect(bucket.call("next")).to eq([task])
      end
    end

    it "wait no longer once they are moved, or without the reminder", :aggregate_failures do
      open_todos = -> { Planner::OpenTodos.new(user:, project: task.project) }
      date = 1.week.from_now.to_date.iso8601
      save(remind_at_date: date)
      open_todos.call.deferred
      patch(move_planner_task_path(task, to: "next"), headers:)
      expect(reminders).to be_empty
      expect(open_todos.call.buckets.last.work_packages).to eq([task])

      save(remind_at_date: date)
      expect(open_todos.call.deferred).to eq([task])
      save
      expect(open_todos.call.buckets.first.work_packages).to eq([task])
    end

    it "do not remind of what is done", :aggregate_failures do
      save(remind_at_date: 1.week.from_now.to_date.iso8601)
      reminder = reminders.sole
      task.reload.update_columns(status_id: closed_status.id)

      expect { Reminders::ScheduleReminderJob.perform_now(reminder.reload) }.not_to change(Notification, :count)

      task.update_columns(status_id: status.id)
      expect { Reminders::ScheduleReminderJob.perform_now(Reminder.find(reminder.id)) }.to change(Notification, :count).by(1)
    end
  end

  describe "ticking a task off", with_flag: { planner: true } do
    let(:task) { Planner::CreateTaskService.new(user:, project: planner_project).call(subject: "Book train").result }
    let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

    subject { patch planner_task_path(task), params: { done: true }, headers: }

    it "closes it, re-renders the list and offers to undo it" do
      subject

      expect(task.reload.status).to eq(closed_status)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('target="planner-open-todos-component"')
      expect(response.body).to include("To-do closed").and include(CGI.escapeHTML(planner_task_path(task, done: false)))
    end

    context "with semantic identifiers", with_settings: { work_packages_identifier: "semantic" } do
      it "finds the task by its project-based id" do
        subject

        expect(planner_task_path(task)).to end_with("/#{task.display_id}")
        expect(task.display_id).to match(WorkPackage::SemanticIdentifier::SEMANTIC_ID_PATTERN)
        expect(task.reload.status).to eq(closed_status)
      end
    end

    context "for a work package outside My space" do
      let(:task) { create(:work_package) }

      it "is not found" do
        subject

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "moving tasks", with_flag: { planner: true } do
    let(:task) { Planner::CreateTaskService.new(user:, project: planner_project).call(subject: "Book train").result }
    let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

    it "queues it up behind what is next, and brings it back on top of the backlog" do
      first = Planner::CreateTaskService.new(user:, project: planner_project).call(subject: "First", bucket: "next").result

      patch(move_planner_task_path(task, to: :next), headers:)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('target="planner-open-todos-component"')
      expect(Planner::Placement.where(bucket: "next").order(:position).map(&:task)).to eq([first, task])

      patch(move_planner_task_path(task, to: :backlog), headers:)

      expect(bucket_of.call(task)).to eq("backlog")
    end

    it "places it where it was dropped" do
      first, last = %w[First Last].map do |subject|
        Planner::CreateTaskService.new(user:, project: planner_project).call(subject:, bucket: "next").result
      end

      put(drop_planner_task_path(task), params: { list_type: "todo", list_id: "next", prev_id: first.id }, headers:)

      expect(response).to have_http_status(:ok)
      expect(Planner::Placement.where(bucket: "next").order(:position).map(&:task)).to eq([first, task, last])
    end

    it "defers it to a later day only", :aggregate_failures do
      get(defer_dialog_planner_task_path(task), headers:)
      expect(response.body).to include("planner-defer-dialog").and include(user.today.tomorrow.iso8601)

      patch(defer_planner_task_path(task, date: user.today), headers:)
      expect(response).to have_http_status(:unprocessable_entity)
      patch(defer_planner_task_path(task, date: "soon"), headers:)
      expect(response).to have_http_status(:bad_request)

      patch(defer_planner_task_path(task, date: 1.week.from_now.to_date), headers:)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("planner-bucket-deferred")
      expect(bucket_of.call(task)).to eq("deferred")

      patch(move_planner_task_path(task, to: :next), headers:)
      expect(bucket_of.call(task)).to eq("next")
    end

    it "refuses an unknown bucket" do
      patch(move_planner_task_path(task, to: :someday), headers:)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(bucket_of.call(task)).to eq("backlog")
    end
  end

  describe "deleting a task", with_flag: { planner: true } do
    let!(:task) { Planner::CreateTaskService.new(user:, project: planner_project).call(subject: "Book train").result }
    let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

    it "offers it in the task menu, after a confirmation" do
      get planner_path

      form = page.find("[data-test-selector='planner-delete-task'] form", visible: :all)
      expect(form[:action]).to eq(planner_task_path(task))
      expect(form["data-turbo-confirm"]).to eq("Are you sure?")
      expect(form).to have_css("input[name='_method'][value='delete']", visible: :all)
    end

    it "deletes it and re-renders the view" do
      expect { delete(planner_task_path(task), headers:) }.to change(WorkPackage, :count).by(-1)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('target="planner-open-todos-component"')
    end

    context "for a work package outside My space" do
      let!(:other) { create(:work_package) }

      it "is not found" do
        expect { delete(planner_task_path(other), headers:) }.not_to change(WorkPackage, :count)
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "adding a to-do from a work package", with_flag: { planner: true } do
    let(:team_project) { create(:project) }
    let!(:work_package) { create(:work_package, project: team_project, subject: "Contact sponsoring partners") }
    let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

    context "when the user can see it" do
      before { create(:member, project: team_project, principal: user, roles: [role]) }

      it "opens the dialog for a to-do about it" do
        get(new_dialog_planner_tasks_path(work_package_id: work_package.display_id), headers:)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Add to-do")
        expect(response.body).to include("planner-add-todo-work-package").and include("Contact sponsoring partners")
        expect(response.body).to match(/value="#{work_package.id}"[^>]*type="hidden" name="task\[work_package_id\]"/)
        expect(response.body).to include('name="task[subject]"').and include("planner--description-editor")
        expect(response.body).not_to include("planner-work-package-autocompleter")
        expect(response.body).to include('name="from_work_package"')
      end

      it "adds a to-do about it and confirms with a flash, without a view to refresh" do
        post(planner_tasks_path,
             params: { task: { work_package_id: work_package.id, subject: "Write Maya about the docs",
                               description: "Docs for the API" },
                       from_work_package: work_package.id },
             headers:)

        task = WorkPackage.last
        expect(task).to have_attributes(subject: "Write Maya about the docs",
                                        description: "Docs for the API")
        expect(Planner::TaskLink.where(user:, task:, work_package:)).to exist
        expect(response.body).to include(%(action="closeDialog" target="#{Planner::AddTodoDialogComponent::DIALOG_ID}"))
        expect(response.body).to include("Added to your backlog.")
        expect(response.body).not_to include("planner-open-todos")
      end
    end

    context "when the user cannot see it" do
      it "is not found" do
        get(new_dialog_planner_tasks_path(work_package_id: work_package.display_id), headers:)

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  context "without the planner flag" do
    it "is not found" do
      subject

      expect(response).to have_http_status(:not_found)
    end
  end
end
