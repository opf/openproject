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

RSpec.describe "Personal workspace restrictions", :skip_csrf, type: :rails_request do
  let!(:task_type) { create(:type_task) }
  let!(:role) { create(:project_role, permissions: ProjectRole::PERMISSIONS_FOR_PROJECT_CREATOR) }
  let(:owner) { create(:user) }
  let!(:workspace) { Planner::ProjectService.new(owner).call.result }

  shared_examples "a workspace that cannot be configured" do
    it "has no project settings" do
      expect(viewer).not_to be_allowed_in_project(:edit_project, workspace)

      %w[general modules work_packages/types versions wiki].each do |page|
        get "/projects/#{workspace.identifier}/settings/#{page}"
        expect(response).to have_http_status(denied), page
      end
    end

    it "keeps its set of modules" do
      call = Projects::EnabledModulesService
               .new(user: viewer, model: workspace)
               .call(enabled_modules: %w[work_package_tracking wiki])

      expect(call).to be_failure
      expect(workspace.reload.enabled_module_names).to match_array(Planner::ProjectService::MODULES)
    end

    it "cannot be renamed or made public" do
      call = Projects::UpdateService.new(user: viewer, model: workspace).call(name: "Ours", public: true)

      expect(call).to be_failure
      expect(workspace.reload).not_to be_public
    end

    it "accepts no other members" do
      call = Members::CreateService
               .new(user: viewer)
               .call(project: workspace, principal: create(:user), roles: [role])

      expect(call).to be_failure
      expect(workspace.reload.users).to contain_exactly(owner)
    end

    it "does not let go of its owner" do
      member = Member.find_by(project: workspace, principal: owner)

      expect(Members::DeleteService.new(user: viewer, model: member).call).to be_failure
    end

    it "cannot be archived" do
      post project_archive_path(workspace)

      expect(response).to have_http_status(:forbidden)
      expect(Projects::ArchiveService.new(user: viewer, model: workspace).call).to be_failure
      expect(workspace.reload).to be_active
    end

    it "cannot be deleted" do
      delete project_path(workspace)

      expect(Projects::ScheduleDeletionService.new(user: viewer, model: workspace).call).to be_failure
      expect(Projects::DeleteService.new(user: viewer, model: workspace).call).to be_failure
      expect(workspace.reload).to be_active
    end
  end

  shared_examples "a workspace open to its owner", with_flag: { planner: true } do
    it "opens the to-dos instead of a project home or a list of work packages" do
      get project_path(workspace)
      expect(response).to redirect_to(planner_path)

      get "/projects/#{workspace.identifier}/dashboard"
      expect(response).to redirect_to(planner_path)

      get project_work_packages_path(workspace)
      expect(response).to redirect_to(planner_path)
    end

    it "offers to-dos, meetings, documents and the wiki in its menu" do
      create(:internal_wiki_provider)

      get project_meetings_path(workspace)

      expect(response).to have_http_status(:ok)
      menu = page.find_by_id("main-menu")
      expect(menu).to have_link("To-dos", href: /#{planner_path}\z/)
      expect(menu).to have_no_css(".work-packages-menu-item")
      expect(menu).to have_css(".meetings-menu-item")
      expect(menu).to have_css(".documents-menu-item")
      expect(menu).to have_css(".wiki-menu--main-item")
      expect(menu).to have_no_css(".overview-menu-item")
      expect(menu).to have_no_css(".settings-menu-item")
    end

    it "lets them work in all modules" do
      %i[create_meetings manage_agendas manage_documents edit_wiki_pages manage_wiki].each do |permission|
        expect(viewer).to be_allowed_in_project(permission, workspace), permission.to_s
      end
    end
  end

  current_user { viewer }

  context "as its owner" do
    let(:viewer) { owner }
    let(:denied) { :forbidden }

    it_behaves_like "a workspace that cannot be configured"
    it_behaves_like "a workspace open to its owner"
  end

  context "as its owner who is an administrator" do
    let(:owner) { create(:admin) }
    let(:viewer) { owner }
    let(:denied) { :forbidden }

    it_behaves_like "a workspace that cannot be configured"
    it_behaves_like "a workspace open to its owner"

    it "sees it and can create work packages in it" do
      expect(Project.visible(viewer)).to include(workspace)
      expect(Project.allowed_to(viewer, :add_work_packages)).to include(workspace)
    end
  end

  context "as an administrator" do
    let(:viewer) { create(:admin) }
    let(:denied) { :not_found }

    it_behaves_like "a workspace that cannot be configured"

    context "with content in the workspace" do
      let!(:task) { create(:work_package, project: workspace, type: task_type, author: owner, subject: "Secret") }
      let!(:wiki_page) { create(:wiki_page, wiki: workspace.wiki, title: "Diary") }
      let!(:meeting) { create(:meeting, project: workspace, author: owner) }
      let!(:document) { create(:document, project: workspace) }

      it "hides all of it" do
        expect(WorkPackage.visible(viewer)).not_to include(task)
        expect(task).not_to be_visible(viewer)
        expect(WikiPage.visible(viewer)).not_to include(wiki_page)
        expect(Meeting.visible(viewer)).not_to include(meeting)
        expect(Document.visible(viewer)).not_to include(document)

        [work_package_path(task), project_work_packages_path(workspace), meeting_path(meeting),
         document_path(document), project_wiki_path(workspace, wiki_page), "/api/v3/work_packages/#{task.id}"].each do |path|
          get path
          expect(response).to have_http_status(:not_found).or(have_http_status(:forbidden)), path
          expect(response.body).not_to include("Secret", "Diary")
        end
      end

      it "still shows it to the owner" do
        expect(WorkPackage.visible(owner)).to include(task)
        expect(WikiPage.visible(owner)).to include(wiki_page)
        expect(Meeting.visible(owner)).to include(meeting)
        expect(Document.visible(owner)).to include(document)
      end
    end

    it "does not show up in project lists, the API or the owner's memberships" do
      expect(workspace).not_to be_visible(viewer)
      expect(Project.visible(viewer)).not_to include(workspace)
      expect(ProjectQuery.new.results).not_to include(workspace)
      expect(Member.visible(viewer).where(project: workspace)).to be_empty
      expect(Capability.visible(viewer).where(context_id: workspace.id)).to be_empty

      %w[projects workspaces].each do |resource|
        get "/api/v3/#{resource}/#{workspace.id}"
        expect(response).to have_http_status(:not_found)
      end
    end

    it "stays hidden while archived" do
      owner.locked!

      expect(workspace.reload).to be_archived
      expect(ProjectQuery.new.results).not_to include(workspace)
      expect(Projects::DeleteService.new(user: viewer, model: workspace).call).to be_failure
    end

    it "is not reported to webhooks for all projects" do
      webhook = create(:webhook, all_projects: true)

      expect(webhook).not_to be_enabled_for_project(workspace.id)
      expect(webhook).to be_enabled_for_project(create(:project).id)
    end

    it "keeps seeing global memberships and other projects, archived ones included" do
      global_member = create(:global_member, principal: owner, roles: [create(:global_role)])
      archived = create(:project, active: false)

      expect(Member.visible(viewer)).to include(global_member)
      expect(ProjectQuery.new.results).to include(archived)
    end

    it "cannot be unarchived by hand while its user is locked" do
      owner.locked!

      expect(Projects::UnarchiveService.new(user: viewer, model: workspace.reload).call).to be_failure
      expect(workspace.reload).to be_archived
    end

    it "leaves other projects as they are" do
      project = create(:project)

      expect(viewer).to be_allowed_in_project(:edit_project, project)
      expect(Projects::ArchiveService.new(user: viewer, model: project).call).to be_success
      expect(Projects::UnarchiveService.new(user: viewer, model: project).call).to be_success
    end
  end
end
