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

RSpec.describe "To-dos about selected text", :skip_csrf, type: :rails_request, with_flag: { planner: true } do
  let!(:status) { create(:default_status) }
  let!(:closed_status) { create(:closed_status) }
  let!(:priority) { create(:default_priority) }
  let(:team_project) { create(:project) }
  let(:work_package) { create(:work_package, project: team_project, description: "The launch date is missing.") }
  let(:owner) { create(:user, member_with_permissions: { team_project => %i[view_work_packages] }) }
  let(:text_anchor) { { place: "description", quote: "launch date", prefix: "The", suffix: "ismissing.", position: 3 } }
  let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:link) { Planner::TaskLink.last }

  current_user { owner }

  def add(subject = "Ask Maya", on: work_package, **anchor)
    post planner_text_todos_path,
         params: { work_package_id: on.id, discussion: { subject:, text_anchor: text_anchor.merge(anchor) } }, headers:
  end

  def listed
    get planner_discussions_path(work_package_id: work_package.id)
    response.parsed_body["discussions"]
  end

  it "adds a private to-do to the backlog, without a thread", :aggregate_failures do
    expect { add }.not_to change { work_package.reload.attributes }

    expect(link).to have_attributes(user: owner, work_package:)
    expect(link.task.subject).to eq("Ask Maya")
    expect(Planner::Discussion.count).to eq(0)
    expect(listed).to contain_exactly(a_hash_including("id" => "todo-#{link.id}", "kind" => "todo", "title" => "Ask Maya",
                                                       "resolved" => false, "quote" => "launch date"))
    get planner_path
    expect(page).to have_test_selector("planner-quote", exact_text: "Description: [...] launch date [...]", normalize_ws: true)

    work_package.update_column(:description, "All dates are set.")
    get planner_path
    expect(page).to have_test_selector("planner-quote", text: "Text has changed")
  end

  describe "on a message of a thread" do
    let(:colleague) { create(:user, member_with_permissions: { team_project => %i[view_work_packages] }) }
    let(:discussion) do
      Planner::Discussion.create!(work_package:, user: colleague, title: "When?", restricted: true,
                                  text_anchor: Planner::TextAnchor.for(work_package, text_anchor))
    end
    let(:message) { discussion.messages.create!(user: colleague, text: "Kim books the **room** on Monday") }
    let(:on_message) do
      { place: "message", message_id: message.id, quote: "room", prefix: "Kimbooksthe", suffix: "onMonday", position: 11 }
    end

    it "leads to the thread, for as long as the user can see it", :aggregate_failures do
      participation = discussion.participations.create!(user: owner)
      add(**on_message)

      expect(listed).to include(a_hash_including("id" => "todo-#{link.id}", "place" => "message", "messageId" => message.id))
      get planner_path
      expect(page).to have_test_selector("planner-quote", exact_text: "Thread message: [...] room [...]", normalize_ws: true)
      expect(page.find("[data-test-selector='planner-context']")[:href])
        .to include("planner_discussion=#{discussion.id}&planner_message=#{message.id}")

      participation.destroy!
      expect(listed).to eq([])
      get planner_path
      expect(page).to have_text("Ask Maya").and have_no_test_selector("planner-quote")
    end

    it "needs access to the thread", :aggregate_failures do
      expect { add(**on_message) }.not_to change(Planner::TaskLink, :count)
      expect(response.body).to include("A to-do can&#39;t be attached to the selected text.")
    end

    it "stays when the thread is deleted" do
      discussion.participations.create!(user: owner)
      add(**on_message)
      discussion.destroy!

      get planner_path
      expect(page).to have_text("Ask Maya").and have_no_test_selector("planner-quote")
    end
  end

  it "stays hidden from everybody else, administrators included", :aggregate_failures do
    add

    [create(:user, member_with_permissions: { team_project => %i[view_work_packages] }), create(:admin)].each do |other|
      login_as other
      expect(listed).to eq([])
      get planner_text_todo_path(link)
      expect(response).to have_http_status(:not_found)
    end
  end

  it "needs a subject and a text, on a work package outside My space", :aggregate_failures do
    add("")
    expect(response.body).to include("Write down what to do first.")
    add(quote: "")
    expect(response.body).to include("A to-do can&#39;t be attached to the selected text.")
    expect(Planner::TaskLink.count).to eq(0)

    add
    expect { add(on: link.task) }.not_to change(Planner::TaskLink, :count)
    expect(response).to have_http_status(:not_found)
  end

  it "shows the to-do, and leaves the text once it is closed", :aggregate_failures do
    add
    get planner_text_todo_path(link)
    expect(response.body).to include("Ask Maya").and include("Only you can see this.")
    expect(response.body).not_to include("Reply")

    patch(planner_task_path(link.task), params: { done: true, from_work_package: work_package.id }, headers:)
    expect(response.body).to include("To-do closed").and include("op-dispatched:planner-discussions-changed")
    expect(listed.first["resolved"]).to be(true)

    delete(planner_task_path(link.task), headers:)
    expect(listed).to eq([])
    expect(Planner::TextAnchor.count).to eq(0)
  end

  it "follows the text when that is edited" do
    add
    work_package.update_column(:description, "The new launch day is missing.")
    moved = { quote: "launch day", prefix: "Thenew", suffix: "ismissing.", position: 6 }

    patch(planner_text_todo_path(link), params: { discussion: { text_anchor: moved } }, headers:)
    expect(link.text_anchor.reload).to have_attributes(quote: "launch day", changed_since?: false)
  end

  it "disappears with access to the internal comment it is about", :aggregate_failures, with_ee: %i[internal_comments] do
    team_project.update!(enabled_internal_comments: true)
    role = owner.members.find_by(project: team_project).roles.first
    role.add_permission!(:view_internal_comments)
    owner.reload
    journal = work_package.journals.last.tap { it.update_columns(notes: "The launch date", internal: true) }
    add(place: "comment", journal_id: journal.id)
    expect(listed.size).to eq(1)

    role.remove_permission!(:view_internal_comments)
    login_as User.find(owner.id)
    expect(listed).to eq([])
  end
end
