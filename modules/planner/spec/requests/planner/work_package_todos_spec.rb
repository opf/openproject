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

RSpec.describe "To-dos tab of a work package", :skip_csrf, type: :rails_request do
  let!(:task_type) { create(:type_task) }
  let!(:status) { create(:default_status) }
  let!(:priority) { create(:default_priority) }
  let!(:role) { create(:project_role, permissions: ProjectRole::PERMISSIONS_FOR_PROJECT_CREATOR) }
  let(:team_project) { create(:project) }
  let(:work_package) { create(:work_package, project: team_project) }
  let(:owner) { create(:user, member_with_permissions: { team_project => %i[view_work_packages] }) }
  let(:colleague) do
    create(:user, member_with_permissions: { team_project => %i[view_work_packages manage_work_package_relations] })
  end
  let(:planner_project) { Planner::ProjectService.new(owner).call.result }
  let(:viewer) { owner }
  let!(:task) do
    User.execute_as(owner) do
      Planner::CreateTaskService
        .new(user: owner, project: planner_project)
        .call(subject: "Ask Maya", work_package:)
        .result
    end
  end

  current_user { viewer }

  before { get planner_work_package_todos_path(work_package) }

  def open_count
    get count_planner_work_package_todos_path(work_package)
    response.parsed_body["count"]
  end

  def create_discussion(title, user: owner, **)
    anchor = Planner::TextAnchor.new(place: "description", quote: "launch", position: 0, source_digest: "")
    Planner::Discussion.create!(user:, work_package:, title:, text_anchor: anchor, **).tap do |discussion|
      discussion.messages.create!(user:, text: title)
    end
  end

  shared_examples "shows no trace of the to-do" do
    it "neither lists nor counts it", :aggregate_failures do
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("Ask Maya")
      expect(open_count).to eq(0)

      get work_package_relations_tab_index_path(work_package)
      expect(page).to have_test_selector("no-relations-blankslate")
      expect(response.body).not_to include("Ask Maya")
    end
  end

  context "with the planner flag", with_flag: { planner: true } do
    it "lists the to-dos of the user" do
      expect(response).to have_http_status(:ok)
      expect(page).to have_test_selector("planner-work-package-todos", text: "My to-dos")
      expect(page).to have_test_selector("planner-work-package-todo-#{task.id}", text: "Ask Maya")
    end

    it "offers to add one" do
      expect(page.find("[data-test-selector='planner-add-work-package-todo']")[:href])
        .to eq(new_dialog_planner_tasks_path(work_package_id: work_package.id))
    end

    it "keeps them out of the relations tab" do
      get work_package_relations_tab_index_path(work_package)

      expect(response.body).not_to include("Ask Maya")
    end

    it "counts the open ones, and lists closed ones last", :aggregate_failures do
      closed = User.execute_as(owner) do
        Planner::CreateTaskService.new(user: owner, project: planner_project).call(subject: "Book a room", work_package:).result
      end
      closed.update_columns(status_id: create(:closed_status).id, start_date: 1.week.ago, due_date: 1.week.ago)

      expect(open_count).to eq(1)
      get planner_work_package_todos_path(work_package)
      expect(response.body.index("Ask Maya")).to be < response.body.index("Book a room")
    end

    it "lists the discussions, with resolved ones last and without those of others that are private", :aggregate_failures do
      create_discussion("Settled", resolved_at: Time.current)
      create_discussion("Open question")
      create_discussion("Secret", user: colleague, restricted: true)

      get planner_work_package_todos_path(work_package)

      discussions = page.find("[data-test-selector='planner-work-package-discussions']")
      expect(discussions.text).to match(/Open question.*“launch”.*1 message.*Settled/m)
      expect(response.body).not_to include("Secret")
      expect(open_count).to eq(1)
    end

    it "is only offered on work packages of other projects", :aggregate_failures do
      item = Redmine::MenuManager.items(:work_package_split_view, nil).root.children.detect { it.name == :todos }

      expect(item.condition.call(team_project)).to be(true)
      expect(item.condition.call(planner_project)).to be(false)
    end

    it "checks a to-do off in place" do
      create(:closed_status)
      patch planner_task_path(task), params: { done: true, from_work_package: work_package.id }, as: :turbo_stream

      expect(task.reload).to be_closed
      expect(response.body).to include("planner-work-package-todo-#{task.id}").and include(I18n.t("planner.mark_open"))
      expect(response.body).not_to include("planner_sidemenu")
    end

    it "lists a to-do as soon as it is added" do
      post planner_tasks_path,
           params: { task: { subject: "Check the docs", work_package_id: work_package.id }, from_work_package: work_package.id },
           as: :turbo_stream

      expect(response.body).to include("planner-work-package-todos").and include("Check the docs")
    end

    context "as a colleague" do
      let(:viewer) { colleague }

      it_behaves_like "shows no trace of the to-do"
    end

    context "as an administrator" do
      let(:viewer) { create(:admin) }

      it_behaves_like "shows no trace of the to-do"
    end

    it "does not count the to-do as a relation" do
      expect(WorkPackageRelationsTab::RelationsMediator.new(work_package:).all_relations_count).to eq(0)
    end

    it "does not let the owner relate the to-do to the work package" do
      call = Relations::CreateService
               .new(user: owner)
               .call(from: task, to: work_package, relation_type: Relation::TYPE_RELATES)

      expect(call).to be_failure
    end
  end

  context "without the planner flag" do
    it "is not available" do
      expect(response).to have_http_status(:not_found)
    end
  end
end
