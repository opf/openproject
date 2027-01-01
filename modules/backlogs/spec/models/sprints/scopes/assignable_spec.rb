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
# along with this program. If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe Sprints::Scopes::Assignable do
  shared_let(:project) { create(:project) }
  shared_let(:other_project) { create(:project) }
  shared_let(:in_planning_sprint_in_project) { create(:sprint, :in_planning, project:) }
  shared_let(:active_sprint_in_project) { create(:sprint, :active, project:) }
  shared_let(:completed_sprint_in_project) { create(:sprint, :completed, project:) }
  shared_let(:in_planning_sprint_in_other_project) { create(:sprint, :in_planning, project: other_project) }
  shared_let(:active_sprint_in_other_project) { create(:sprint, :active, project: other_project) }
  shared_let(:completed_sprint_in_other_project) { create(:sprint, :completed, project: other_project) }
  # WPs only exist so that the sharing aspect is (rudimentarily) tested.
  # It is not the goal of this spec to retest the whole of .for_project
  shared_let(:wp_in_other_project_in_planning_sprint) do
    create(:work_package, sprint: in_planning_sprint_in_other_project, project:)
  end
  shared_let(:wp_in_other_project_in_active_sprint) do
    create(:work_package, sprint: active_sprint_in_other_project, project:)
  end
  shared_let(:wp_in_other_project_in_completed_sprint) do
    create(:work_package, sprint: completed_sprint_in_other_project, project:)
  end
  shared_let(:role) { create(:project_role, permissions: %i[view_sprints view_work_packages]) }
  shared_let(:user) do
    create(:user,
           member_with_roles: { project => role, other_project => role })
  end

  context "when the user has permission to view sprints in the project" do
    it "returns sprints that are in_planning or active and shared or native to the project" do
      expect(Sprint.assignable(project:,
                               user:))
        .to contain_exactly(in_planning_sprint_in_project,
                            active_sprint_in_project,
                            in_planning_sprint_in_other_project,
                            active_sprint_in_other_project)
    end

    it "returns sprints that are in_planning or active and native to the project" do
      expect(Sprint.assignable(project: other_project,
                               user:))
        .to contain_exactly(in_planning_sprint_in_other_project,
                            active_sprint_in_other_project)
    end
  end

  context "when the user lacks permission to view sprints in the project" do
    before do
      role.remove_permission!(:view_sprints)
    end

    it "returns no sprints" do
      expect(Sprint.assignable(project:,
                               user:))
        .to be_empty
    end
  end

  context "with a project sharing its sprints with a receiving project" do
    shared_let(:sharing_project) { create(:project, sprint_sharing: "share_all_projects") }
    shared_let(:receiving_project) { create(:project, sprint_sharing: "receive_shared") }
    shared_let(:in_planning_sprint_in_sharing_project) do
      create(:sprint, :in_planning, project: sharing_project)
    end
    shared_let(:completed_sprint_in_sharing_project) { create(:sprint, :completed, project: sharing_project) }

    context "when the user can view sprints in the receiving project only" do
      let(:user) { create(:user, member_with_roles: { receiving_project => role }) }

      it "returns the open shared sprints" do
        expect(Sprint.assignable(project: receiving_project,
                                 user:))
          .to contain_exactly(in_planning_sprint_in_sharing_project)
      end
    end

    context "when the user can view sprints in the sharing project only" do
      let(:user) do
        create(:user,
               member_with_roles: { sharing_project => role,
                                    receiving_project => create(:project_role,
                                                                permissions: %i[view_work_packages]) })
      end

      it "returns no sprints for the receiving project" do
        expect(Sprint.assignable(project: receiving_project,
                                 user:))
          .to be_empty
      end
    end
  end

  context "with team managed sprints", with_flag: { team_managed_sprints: true } do
    shared_let(:team_owner) do
      create(:project, sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                       sprint_management: Projects::SprintSettings::TEAM_MANAGED)
    end
    shared_let(:team) { create(:project, parent: team_owner, sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED) }
    shared_let(:in_planning_sprint) { create(:sprint, :in_planning, project: team_owner) }
    shared_let(:active_sprint) { create(:sprint, :in_planning, project: team_owner) }
    shared_let(:completed_sprint) { create(:sprint, :in_planning, project: team_owner) }
    shared_let(:completed_elsewhere_sprint) { create(:sprint, :in_planning, project: team_owner) }

    let(:user) { create(:user, member_with_roles: { team => role }) }

    before do
      create(:sprint_execution, sprint: active_sprint, project: team)
      create(:sprint_execution, :completed, sprint: completed_sprint, project: team)
      create(:sprint_execution, :completed, sprint: completed_elsewhere_sprint, project: team_owner)
    end

    it "returns the sprints the project has not completed" do
      expect(Sprint.assignable(project: team, user:))
        .to contain_exactly(in_planning_sprint, active_sprint, completed_elsewhere_sprint)
    end
  end
end
