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

RSpec.describe "To-dos from selected text", :skip_csrf, type: :rails_request do
  let!(:status) { create(:default_status) }
  let!(:closed_status) { create(:closed_status) }
  let!(:priority) { create(:default_priority) }
  let(:team_project) { create(:project) }
  let(:owner) { create(:user, member_with_permissions: { team_project => %i[view_work_packages] }) }
  let(:work_package) { create(:work_package, project: team_project, description: "The launch date is missing.") }
  let(:text_anchor) { { place: "description", quote: "launch date", prefix: "The", suffix: "ismissing.", position: 3 } }
  let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:viewer) { owner }

  current_user { viewer }

  def create_todo(**task)
    post planner_tasks_path,
         params: { task: { work_package_id: work_package.id, subject: "", date: "2026-12-28", day_part: "morning",
                           text_anchor:, **task },
                   from_work_package: work_package.id },
         headers:
  end

  def todo = User.execute_as(owner) { Planner::TaskLink.last.task }

  context "with the planner flag", with_flag: { planner: true } do
    it "creates a to-do that knows its text, without changing the work package", :aggregate_failures do
      expect { create_todo }.not_to change { work_package.reload.attributes }

      expect(todo.subject).to eq("launch date")
      expect(Planner::TextAnchor.last).to have_attributes(place: "description", quote: "launch date", position: 3)
      expect(response.body).to include("op-dispatched:planner-text-todos-changed").and include("planner-quote")
    end

    it "names the to-do after its first message, as plain text of up to 80 characters", :aggregate_failures do
      message = "Ask **Maya** when the launch is, and whether the press team has been told about the new date yet"
      create_todo(message:)

      expect(todo.subject).to eq("Ask Maya when the launch is, and whether the press team has been told about...")
      expect(todo.subject.length).to be <= 80
      expect(Planner::TextAnchor.last.quote).to eq("launch date")
      expect(todo.journals.last).to have_attributes(user: owner, notes: message)
    end

    it "refuses text that cannot be attached" do
      work_package

      expect { create_todo(text_anchor: text_anchor.merge(quote: "")) }.not_to change(WorkPackage, :count)
      expect(response.body).to include("The selected text can&#39;t be attached to a to-do.")
    end

    describe "an existing to-do" do
      before { create_todo(subject: "Ask Maya") }

      it "is listed with its text" do
        get planner_text_todos_path(work_package_id: work_package.id)

        expect(response.parsed_body)
          .to contain_exactly(a_hash_including("id" => todo.id, "subject" => "Ask Maya", "done" => false,
                                               "place" => "description", "quote" => "launch date", "journalId" => nil))
      end

      it "is previewed with its latest message, as plain text", :aggregate_failures do
        ["First", "She is **away** <b>now</b>"].each do |message|
          post(comment_planner_text_todo_path(todo), params: { message: }, headers:)
        end

        get planner_text_todos_path(work_package_id: work_package.id)

        preview = Capybara.string(response.parsed_body.first["preview"])
        expect(preview).to have_text("Ask Maya").and have_text("She is away now").and have_text("2 messages")
        expect(preview).to have_no_text("First")
        expect(preview).to have_no_css("b, em")
      end

      it "is not looked for on to-dos themselves" do
        get planner_text_todos_path(work_package_id: todo.id)

        expect(response).to have_http_status(:not_found)
      end

      it "is shown with its messages, and takes new ones", :aggregate_failures do
        post(comment_planner_text_todo_path(todo), params: { message: "She is **away**" }, headers:)
        expect(response.body).to include("<strong>away</strong>")

        get planner_text_todo_path(todo)
        expect(response.body).to include("planner-text-todo").and include("Ask Maya").and include("<strong>away</strong>")
        expect(todo.journals.last).to have_attributes(user: owner, notes: "She is **away**")
      end

      it "refuses an empty message" do
        expect { post(comment_planner_text_todo_path(todo), params: { message: " " }, headers:) }
          .not_to change { todo.journals.where.not(notes: [nil, ""]).count }
      end

      it "can be checked off and planned", :aggregate_failures do
        patch(planner_text_todo_path(todo), params: { done: true }, headers:)
        expect(todo).to be_closed
        expect(response.body).to include("op-dispatched:planner-text-todos-changed")

        patch(planner_text_todo_path(todo), params: { task: { date: "2026-12-30", day_part: "evening" } }, headers:)
        expect(todo.due_date).to eq(Date.new(2026, 12, 30))
        expect(Planner::DayPartField.find.day_part_of(todo)).to eq(:evening)
      end

      it "offers to undo checking it off", :aggregate_failures do
        patch(planner_text_todo_path(todo, done: true), headers:)
        expect(response.body).to include("To-do closed").and include(planner_text_todo_path(todo, done: false))

        patch(planner_text_todo_path(todo, done: false), headers:)
        expect(todo).not_to be_closed
        expect(response.body).not_to include("To-do closed")
      end

      it "follows its text when that is edited", :aggregate_failures do
        work_package.update_column(:description, "The new launch day is missing.")
        moved = { quote: "launch day", prefix: "Thenew", suffix: "ismissing.", position: 6, place: "comment" }
        patch(planner_text_todo_path(todo), params: { task: { text_anchor: moved } }, headers:)

        expect(Planner::TextAnchor.last)
          .to have_attributes(quote: "launch day", prefix: "Thenew", position: 6, place: "description", changed_since?: false)

        patch(planner_text_todo_path(todo), params: { task: { text_anchor: moved.merge(quote: "") } }, headers:)
        expect(response).to have_http_status(:unprocessable_entity)
        expect(Planner::TextAnchor.last.quote).to eq("launch day")
      end

      it "quotes its text in My planner, noting when that has changed", :aggregate_failures do
        todo.update_columns(start_date: owner.today, due_date: owner.today)
        get planner_path
        expect(page).to have_test_selector("planner-quote", text: "“launch date”")
        expect(page).to have_no_text("Text has changed")

        work_package.update_column(:description, "All dates are set.")
        get planner_path
        expect(page).to have_test_selector("planner-quote", text: "Text has changed")
      end

      it "no longer shows its text once the user cannot see the work package", :aggregate_failures do
        Member.where(principal: owner, project: team_project).destroy_all
        todo.update_columns(start_date: owner.today, due_date: owner.today)

        get planner_text_todo_path(todo)
        expect(response).to have_http_status(:not_found)
        get planner_path
        expect(page).not_to have_test_selector("planner-quote")
      end

      %i[user admin].each do |kind|
        context "for another #{kind}" do
          let(:other) do
            create(kind, member_with_permissions: { team_project => %i[view_work_packages] })
          end

          before { login_as other }

          it "stays hidden", :aggregate_failures do
            get planner_text_todos_path(work_package_id: work_package.id)
            expect(response.parsed_body).to eq([])

            get planner_text_todo_path(todo)
            expect(response).to have_http_status(:not_found)

            post(comment_planner_text_todo_path(todo), params: { message: "Hi" }, headers:)
            expect(response).to have_http_status(:not_found)
          end
        end
      end
    end

    it "does not create a space for merely looking at a work package" do
      get planner_text_todos_path(work_package_id: work_package.id)

      expect(response.parsed_body).to eq([])
      expect(Project.personal_workspaces).to be_empty
    end
  end

  it "is not available without the planner flag", :aggregate_failures do
    get planner_text_todos_path(work_package_id: work_package.id)
    expect(response).to have_http_status(:not_found)

    get home_path
    expect(response.body).not_to include("planner--text-todos")
  end
end
