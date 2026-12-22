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

      %w[general modules work_packages/types versions].each do |page|
        get "/projects/#{workspace.identifier}/settings/#{page}"
        expect(response).to have_http_status(:forbidden), page
      end
    end

    it "keeps its set of modules" do
      call = Projects::EnabledModulesService
               .new(user: viewer, model: workspace)
               .call(enabled_modules: %w[work_package_tracking wiki])

      expect(call).to be_failure
      expect(workspace.reload.enabled_module_names).to eq(%w[work_package_tracking])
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
  end

  current_user { viewer }

  context "as its owner" do
    let(:viewer) { owner }

    it_behaves_like "a workspace that cannot be configured"
  end

  context "as an administrator" do
    let(:viewer) { create(:admin) }

    it_behaves_like "a workspace that cannot be configured"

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
