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

RSpec.describe Planner::OrphanedProjectService do
  let!(:task) { create(:type_task) }
  let!(:role) do
    create(:project_role, permissions: ProjectRole::PERMISSIONS_FOR_PROJECT_CREATOR + %i[view_work_packages])
  end
  let(:user) { create(:user) }
  let!(:planner_project) { Planner::ProjectService.new(user).call.result }
  let(:member) { Member.find_by(project: planner_project, principal: user) }

  subject { Members::DeleteService.new(user: User.system, model: member, contract_class: EmptyContract).call }

  it "schedules the deletion of the user's My space project once they are gone" do
    expect { subject }.to have_enqueued_job(Projects::DeleteProjectJob).with(user: User.system, project: planner_project)
    expect(planner_project.reload).to be_archived
  end

  context "when the user is deleted" do
    let!(:to_do) { create(:work_package, project: planner_project, type: task, author: user) }
    let!(:wiki_page) { create(:wiki_page, wiki: planner_project.wiki) }
    let!(:meeting) { create(:meeting, project: planner_project, author: user) }
    let!(:document) { create(:document, project: planner_project) }

    def delete_user
      perform_enqueued_jobs { Principals::DeleteJob.perform_now(user) }
    end

    it "deletes the workspace with everything in it" do
      delete_user

      [user, planner_project, to_do, wiki_page, meeting, document].each do |record|
        expect(record.class).not_to exist(record.id), record.class.name
      end
    end

    it "also deletes a workspace archived because the user was locked" do
      user.locked!
      delete_user

      expect(Project).not_to exist(planner_project.id)
    end
  end

  context "when someone else is still a member" do
    before { create(:member, project: planner_project, principal: create(:user), roles: [role]) }

    it "keeps the project" do
      expect { subject }.not_to have_enqueued_job(Projects::DeleteProjectJob)
    end
  end

  context "when a global role membership is removed" do
    let(:member) { create(:global_member, principal: user, roles: [create(:global_role)]) }

    it "keeps the project" do
      expect { subject }.not_to have_enqueued_job(Projects::DeleteProjectJob)
      expect(planner_project.reload).not_to be_archived
    end
  end

  context "when the member leaves another project" do
    let(:other_project) { create(:project) }
    let(:member) { create(:member, project: other_project, principal: user, roles: [role]) }

    it "keeps both projects" do
      expect { subject }.not_to have_enqueued_job(Projects::DeleteProjectJob)
      expect(other_project.reload).not_to be_archived
    end
  end
end
