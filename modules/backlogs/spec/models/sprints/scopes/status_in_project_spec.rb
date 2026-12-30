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

RSpec.describe Sprints::Scopes::StatusInProject, with_flag: { team_managed_sprints: true } do
  shared_let(:team_owner) do
    create(:project, sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                     sprint_management: Projects::SprintSettings::TEAM_MANAGED)
  end
  shared_let(:central_owner) do
    create(:project, sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                     sprint_management: Projects::SprintSettings::CENTRALLY_MANAGED)
  end
  shared_let(:team) { create(:project, parent: team_owner, sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED) }

  # Team managed sprints: the central state is deliberately contradicting the team's execution.
  shared_let(:team_in_planning) { create(:sprint, :active, project: team_owner, name: "Team in planning") }
  shared_let(:team_active) { create(:sprint, :completed, project: team_owner, name: "Team active") }
  shared_let(:team_completed) { create(:sprint, :in_planning, project: team_owner, name: "Team completed") }
  shared_let(:team_active_elsewhere) { create(:sprint, :in_planning, project: team_owner, name: "Active elsewhere") }

  shared_let(:central_in_planning) { create(:sprint, :in_planning, project: central_owner, name: "Central in planning") }
  shared_let(:central_active) { create(:sprint, :active, project: central_owner, name: "Central active") }
  shared_let(:central_completed) { create(:sprint, :completed, project: central_owner, name: "Central completed") }

  shared_let(:executions) do
    [
      create(:sprint_execution, sprint: team_active, project: team),
      create(:sprint_execution, :completed, sprint: team_completed, project: team),
      create(:sprint_execution, sprint: team_active_elsewhere, project: team_owner),
      # Ignored, since the sprint is centrally managed.
      create(:sprint_execution, :completed, sprint: central_in_planning, project: team)
    ]
  end

  describe ".in_planning_in" do
    it "returns team managed sprints without an execution of the project and centrally planned sprints" do
      expect(Sprint.in_planning_in(team))
        .to contain_exactly(team_in_planning, team_active_elsewhere, central_in_planning)
    end
  end

  describe ".active_in" do
    it "returns team managed sprints with an active execution of the project and centrally active sprints" do
      expect(Sprint.active_in(team)).to contain_exactly(team_active, central_active)
    end

    it "evaluates the executions of the given project" do
      expect(Sprint.active_in(team_owner)).to contain_exactly(team_active_elsewhere, central_active)
    end
  end

  describe ".completed_in" do
    it "returns team managed sprints with a completed execution of the project and centrally completed sprints" do
      expect(Sprint.completed_in(team)).to contain_exactly(team_completed, central_completed)
    end
  end

  describe ".not_completed_in" do
    it "returns team managed sprints without a completed execution of the project and centrally open sprints" do
      expect(Sprint.not_completed_in(team))
        .to contain_exactly(team_in_planning, team_active, team_active_elsewhere, central_in_planning, central_active)
    end
  end

  it "can be combined with other scopes" do
    expect(Sprint.for_project(team).active_in(team)).to contain_exactly(team_active)
  end

  context "when the team managed owner no longer shares its sprints" do
    before { team_owner.update_column(:settings, team_owner.settings.merge("sprint_sharing" => "no_sharing")) }

    it "falls back to the central state" do
      expect(Sprint.active_in(team)).to contain_exactly(team_in_planning, central_active)
    end
  end

  context "with the team_managed_sprints feature flag inactive", with_flag: { team_managed_sprints: false } do
    it "uses the central state of all sprints" do
      expect(Sprint.in_planning_in(team))
        .to contain_exactly(team_completed, team_active_elsewhere, central_in_planning)
      expect(Sprint.active_in(team)).to contain_exactly(team_in_planning, central_active)
      expect(Sprint.completed_in(team)).to contain_exactly(team_active, central_completed)
    end
  end
end
