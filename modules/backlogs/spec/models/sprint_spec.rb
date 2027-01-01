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

RSpec.describe Sprint do
  let(:project) { create(:project) }
  let(:started_at) { nil }
  let(:completed_at) { nil }

  subject(:sprint) do
    described_class.new(name: "Sprint 1",
                        project:,
                        start_date: Time.zone.today,
                        finish_date: Time.zone.today + 14.days,
                        started_at:,
                        completed_at:)
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_presence_of(:project) }

    it "allows nil start and finish dates" do
      sprint.start_date = nil
      sprint.finish_date = nil
      expect(sprint).to be_valid
    end

    it "allows a nil finish date when start date is present" do
      sprint.start_date = Time.zone.today
      sprint.finish_date = nil
      expect(sprint).to be_valid
    end

    it { is_expected.not_to validate_presence_of(:started_at) }

    context "with completed_at set" do
      let(:completed_at) { Time.zone.now }

      it { is_expected.to validate_presence_of(:started_at) }
    end

    context "with active sprint validation" do
      let(:started_at) { Time.zone.now }

      it { is_expected.to validate_presence_of(:start_date) }
      it { is_expected.to validate_presence_of(:finish_date) }

      it "validates finish_date is after or equal to start_date" do
        sprint.finish_date = sprint.start_date - 1.day
        expect(sprint).not_to be_valid
        expect(sprint.errors[:finish_date]).to include(/must be greater than or equal to/)
      end

      it "does not validate finish_date comparison when start_date is nil" do
        sprint.start_date = nil
        sprint.finish_date = Time.zone.today
        expect(sprint).not_to be_valid
        expect(sprint.errors[:start_date]).to be_present
        expect(sprint.errors[:finish_date]).not_to include(/must be greater than or equal to/)
      end

      it "still validates finish_date presence even when start_date is nil" do
        sprint.start_date = nil
        sprint.finish_date = nil
        expect(sprint).not_to be_valid
        expect(sprint.errors[:finish_date]).to be_present
      end

      it "allows one active sprint per project" do
        expect(sprint).to be_valid
      end

      it "prevents multiple active sprints in the same project" do
        create(:sprint, :active, project:)
        expect(sprint).not_to be_valid
        expect(sprint.errors[:status]).to include("only one active sprint is allowed per project.")
      end

      it "allows multiple active sprints in different projects" do
        other_project = create(:project)
        create(:sprint, :active, project: other_project)
        expect(sprint).to be_valid
      end

      it "prevents an active sprint when another active sprint is shared into the project" do
        parent = create(:project, sprint_sharing: "share_subprojects")
        receiving_project = create(:project, parent:, sprint_sharing: "receive_shared")
        create(:sprint, :active, project: parent)
        sprint.project = receiving_project

        expect(sprint).not_to be_valid
        expect(sprint.errors[:status]).to include("only one active sprint is allowed per project.")
      end

      it "allows updating an existing active sprint" do
        sprint.save!
        sprint.name = "Updated Sprint"
        expect(sprint).to be_valid
      end

      it "allows multiple non-active sprints in the same project" do
        create(:sprint, :completed, project:)
        create(:sprint, :in_planning, project:)
        sprint.started_at = nil
        expect(sprint).to be_valid
      end
    end
  end

  describe "statuses" do
    it "has the correct values" do
      expect(described_class.statuses.keys).to contain_exactly("in_planning", "active", "completed")
    end

    it "status defaults to in_planning" do
      expect(sprint).to be_in_planning
    end
  end

  describe "status derived from started_at and completed_at" do
    it "derives the status and the predicates from timestamps" do
      expect(described_class.new)
        .to have_attributes(status: "in_planning", in_planning?: true, active?: false, completed?: false)
      expect(described_class.new(started_at: 1.day.ago))
        .to have_attributes(status: "active", in_planning?: false, active?: true, completed?: false)
      expect(described_class.new(started_at: 2.days.ago, completed_at: 1.day.ago))
        .to have_attributes(status: "completed", in_planning?: false, active?: false, completed?: true)
    end

    it "follows setting start timestamp" do
      sprint = create(:sprint, :in_planning)

      expect { sprint.update!(started_at: Time.zone.now) }.to change(sprint, :status).from("in_planning").to("active")
    end

    it "follows setting completed timestamp" do
      sprint = create(:sprint, :active)

      expect { sprint.update!(completed_at: Time.zone.now) }.to change(sprint, :status).from("active").to("completed")
    end

    it "follows clearing start timestamp" do
      sprint = create(:sprint, :active)

      expect { sprint.update!(started_at: nil) }.to change(sprint, :status).from("active").to("in_planning")
    end

    it "follows clearing completed timestamp" do
      sprint = create(:sprint, :completed)

      expect { sprint.update!(completed_at: nil) }.to change(sprint, :status).from("completed").to("active")
    end

    it "cannot have its status assigned" do
      expect(described_class.new).not_to respond_to(:status=)
    end

    it "scopes by the derived status" do
      in_planning = create(:sprint)
      active = create(:sprint, :active)
      completed = create(:sprint, :completed)

      expect(described_class.in_planning).to contain_exactly(in_planning)
      expect(described_class.active).to contain_exactly(active)
      expect(described_class.completed).to contain_exactly(completed)
      expect(described_class.not_completed).to contain_exactly(in_planning, active)
    end
  end

  describe "associations" do
    it { is_expected.to have_many(:work_packages).inverse_of(:sprint).dependent(:nullify) }
    it { is_expected.to have_many(:task_boards).dependent(:nullify) }
    it { is_expected.to have_many(:goals).class_name("SprintGoal").inverse_of(:sprint).dependent(:delete_all) }
    it { is_expected.to have_many(:executions).class_name("SprintExecution").inverse_of(:sprint).dependent(:delete_all) }
    it { is_expected.to belong_to(:project) }
  end

  describe "nested goal attributes" do
    let(:sprint) { create(:sprint, project:) }

    it { is_expected.to accept_nested_attributes_for(:goals).allow_destroy(true).limit(1) }

    it "assigns goal attributes" do
      sprint.assign_attributes(
        goals_attributes: [{ project_id: project.id, text: "Ship MVP" }]
      )

      expect(sprint.goals.first).to have_attributes(project_id: project.id, text: "Ship MVP")
    end

    it "rejects blank new goals" do
      expect do
        sprint.assign_attributes(
          goals_attributes: [{ project_id: project.id, text: "" }]
        )
      end.not_to change { sprint.goals.length }
    end

    it "marks existing blanked goals for destruction" do
      goal = create(:sprint_goal, sprint:, project:, text: "Old goal")

      sprint.assign_attributes(
        goals_attributes: [{ id: goal.id, text: "", _destroy: "1" }]
      )

      expect(sprint.goals.find { |sprint_goal| sprint_goal.id == goal.id }).to be_marked_for_destruction
    end

    it "limits nested assignment to one contextual goal" do
      expect do
        sprint.assign_attributes(
          goals_attributes: [
            { project_id: project.id, text: "First goal" },
            { project_id: project.id, text: "Second goal" }
          ]
        )
      end.to raise_error(ActiveRecord::NestedAttributes::TooManyRecords)
    end
  end

  describe "order by name" do
    it "orders numbers naturally" do
      sprint10 = create(:sprint, project:, name: "Sprint 10")
      sprint2 = create(:sprint, project:, name: "Sprint 2")
      sprint1 = create(:sprint, project:, name: "Sprint 1")

      expect(described_class.order(:name)).to eq([sprint1, sprint2, sprint10])
    end
  end

  describe "#task_board_for" do
    let(:sprint) { create(:sprint, project:) }
    let(:other_project) { create(:project) }

    context "when a sprint task board exists" do
      let!(:board) do
        create(:board_grid_with_query,
               project:,
               name: "Renamed board",
               linked: sprint)
      end

      it "returns the existing board for the requested project" do
        expect(sprint.task_board_for(project)).to eq(board)
      end

      it "supports multiple task boards across projects" do
        other_board = create(:board_grid_with_query, project: other_project, linked: sprint)

        expect(sprint.task_board_for(project)).to eq(board)
        expect(sprint.task_board_for(other_project)).to eq(other_board)
      end
    end

    context "when only same-name or same-filter boards exist" do
      let!(:same_name_board) { create(:board_grid_with_query, project:, name: "#{project.name}: #{sprint.name}") }
      let!(:matching_filters_board) do
        create(:board_grid_with_query,
               project:,
               options: {
                 "filters" => [{ "sprint_id" => { "operator" => "=", "values" => [sprint.id.to_s] } }]
               })
      end

      it "returns nil" do
        expect(sprint.task_board_for(project)).to be_nil
      end
    end

    context "when only another project's board exists" do
      let!(:other_board) { create(:board_grid_with_query, project: other_project, linked: sprint) }

      it "returns nil for the requested project" do
        expect(sprint.task_board_for(project)).to be_nil
      end
    end
  end

  describe "work_package association" do
    let(:sprint) { create(:sprint, project:) }
    let(:work_package) { create(:work_package, project:, sprint:) }

    it "can have work packages associated" do
      expect(sprint.work_packages).to include(work_package)
    end

    it "nullifies work_package sprint_id when destroyed" do
      work_package_id = work_package.id
      sprint.destroy!
      expect(WorkPackage.find(work_package_id).sprint_id).to be_nil
    end
  end

  describe "#work_packages_for" do
    let(:sprint) { create(:sprint, project:) }
    let(:other_project) { create(:project) }
    let!(:wp1) { create(:work_package, project:, sprint:) }
    let!(:wp2) { create(:work_package, project:, sprint:) }
    let!(:wp3_no_position) do
      create(:work_package, project:, sprint:).tap { |wp| wp.update_columns(position: nil) }
    end
    let!(:wp_other) { create(:work_package, project: other_project, sprint:) }

    context "when the association is not preloaded" do
      it "returns only work packages belonging to the given project with one query" do
        expect { sprint.work_packages_for(project) }.to have_a_query_limit(1)
        expect(sprint.work_packages_for(project)).to contain_exactly(wp1, wp2, wp3_no_position)
      end

      it "excludes work packages from other projects" do
        expect(sprint.work_packages_for(project)).not_to include(wp_other)
      end

      it "orders positioned work packages by position, with nil positions last" do
        expect(sprint.work_packages_for(project).to_a).to eq([wp1, wp2, wp3_no_position])
      end
    end

    context "when the association is preloaded" do
      before { sprint.work_packages.load }

      it "returns only work packages belonging to the given project without querying" do
        expect { sprint.work_packages_for(project) }.to have_a_query_limit(0)
        expect(sprint.work_packages_for(project)).to contain_exactly(wp1, wp2, wp3_no_position)
      end

      it "excludes work packages from other projects" do
        expect(sprint.work_packages_for(project)).not_to include(wp_other)
      end

      it "orders positioned work packages by position, with nil positions last" do
        expect(sprint.work_packages_for(project)).to eq([wp1, wp2, wp3_no_position])
      end
    end
  end

  describe "#owned_by?" do
    let(:sprint) { create(:sprint, project:) }
    let(:other_project) { create(:project) }

    it "returns true when the sprint belongs to the given project" do
      expect(sprint.owned_by?(project)).to be true
    end

    it "returns false when the sprint belongs to a different project" do
      expect(sprint.owned_by?(other_project)).to be false
    end
  end

  describe "#shared_with?" do
    let(:sprint) { create(:sprint, project:) }
    let(:receiver_project) { create(:project, sprint_sharing: "receive_shared") }
    let(:other_project) { create(:project, sprint_sharing: "no_sharing") }

    context "when the sprint is owned by the project" do
      it "returns false" do
        expect(sprint.shared_with?(project)).to be false
      end
    end

    context "when the sprint is visible to the project but not owned" do
      before do
        project.update(sprint_sharing: "share_all_projects")
      end

      it "returns true" do
        expect(sprint.shared_with?(receiver_project)).to be true
      end
    end

    context "when the sprint is not visible to the project" do
      it "returns false" do
        expect(sprint.shared_with?(other_project)).to be false
      end
    end

    context "with subproject sharing" do
      let(:parent_project) { create(:project, sprint_sharing: "share_subprojects") }
      let(:child_project) { create(:project, parent: parent_project, sprint_sharing: "receive_shared") }
      let(:parent_sprint) { create(:sprint, project: parent_project) }

      it "returns true when sprint is shared from parent to child" do
        expect(parent_sprint.shared_with?(child_project)).to be true
      end

      it "returns false for the owning parent project" do
        expect(parent_sprint.shared_with?(parent_project)).to be false
      end
    end

    context "with work package assignment to unrelated project" do
      let(:unrelated_sprint) { create(:sprint, project: other_project) }

      before do
        create(:work_package, project:, sprint: unrelated_sprint)
      end

      it "returns true when sprint is visible via work package assignment" do
        expect(unrelated_sprint.shared_with?(project)).to be true
      end
    end
  end

  describe "#visible_to?" do
    let(:sprint) { create(:sprint, project:) }
    let(:receiver_project) { create(:project, sprint_sharing: "receive_shared") }
    let(:other_project) { create(:project, sprint_sharing: "no_sharing") }

    context "when the sprint is owned by the project" do
      it "returns true" do
        expect(sprint.visible_to?(project)).to be true
      end
    end

    context "when the sprint is shared with the project" do
      before do
        project.update(sprint_sharing: "share_all_projects")
      end

      it "returns true" do
        expect(sprint.visible_to?(receiver_project)).to be true
      end
    end

    context "when the sprint is not visible to the project" do
      it "returns false" do
        expect(sprint.visible_to?(other_project)).to be false
      end
    end

    context "with global sharing" do
      let(:global_sharer) { create(:project, sprint_sharing: "share_all_projects") }
      let(:global_sprint) { create(:sprint, project: global_sharer) }

      it "returns true for projects that receive shared sprints" do
        expect(global_sprint.visible_to?(receiver_project)).to be true
      end

      it "returns true for the owning project" do
        expect(global_sprint.visible_to?(global_sharer)).to be true
      end

      it "returns false for projects with no_sharing mode" do
        expect(global_sprint.visible_to?(other_project)).to be false
      end
    end

    context "with subproject sharing" do
      let(:parent_project) { create(:project, sprint_sharing: "share_subprojects") }
      let(:child_project) { create(:project, parent: parent_project, sprint_sharing: "receive_shared") }
      let(:grandchild_project) { create(:project, parent: child_project, sprint_sharing: "receive_shared") }
      let(:parent_sprint) { create(:sprint, project: parent_project) }

      it "returns true for direct child receiving shared sprints" do
        expect(parent_sprint.visible_to?(child_project)).to be true
      end

      it "returns true for grandchild receiving shared sprints" do
        expect(parent_sprint.visible_to?(grandchild_project)).to be true
      end

      it "returns true for the owning parent project" do
        expect(parent_sprint.visible_to?(parent_project)).to be true
      end
    end

    context "with work package assignment" do
      let(:unrelated_project) { create(:project, sprint_sharing: "no_sharing") }
      let(:unrelated_sprint) { create(:sprint, project: unrelated_project) }

      before do
        create(:work_package, project:, sprint: unrelated_sprint)
      end

      it "returns true when sprint is visible via work package assignment" do
        expect(unrelated_sprint.visible_to?(project)).to be true
      end

      it "returns true for the owning project" do
        expect(unrelated_sprint.visible_to?(unrelated_project)).to be true
      end
    end
  end

  describe "#goal_for" do
    let(:sprint) { create(:sprint, project:) }
    let!(:sprint_goal) { create(:sprint_goal, sprint:, project:, text: "Ship dashboard") }

    it "returns the goal for the given project" do
      expect(sprint.goal_for(project)).to eq(sprint_goal)
    end

    it "returns nil when no goal exists for the project" do
      other_project = create(:project)
      expect(sprint.goal_for(other_project)).to be_nil
    end

    it "returns an in-memory goal for an unsaved sprint" do
      sprint = build(:sprint, project:)
      sprint_goal = sprint.goals.build(project:, text: "Ship dashboard")

      expect(sprint.goal_for(project)).to eq(sprint_goal)
    end
  end

  describe "#goal_text_for" do
    let(:sprint) { create(:sprint, project:) }

    it "returns the goal text for the given project" do
      create(:sprint_goal, sprint:, project:, text: "Ship dashboard")

      expect(sprint.goal_text_for(project)).to eq("Ship dashboard")
    end

    it "returns nil when no goal exists for the project" do
      other_project = create(:project)

      expect(sprint.goal_text_for(other_project)).to be_nil
    end
  end

  describe "team managed execution state", with_flag: { team_managed_sprints: true } do
    let(:sprint_sharing) { Projects::SprintSettings::SHARE_SUBPROJECTS }
    let(:sprint_management) { Projects::SprintSettings::TEAM_MANAGED }
    let(:owner) { create(:project, sprint_sharing:, sprint_management:) }
    let(:team) { create(:project, parent: owner, sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED) }
    let(:central_started_at) { 3.days.ago.change(usec: 0) }
    let(:central_completed_at) { 1.day.ago.change(usec: 0) }
    let(:team_started_at) { 2.days.ago.change(usec: 0) }
    let(:sprint) do
      create(:sprint, :completed, project: owner, started_at: central_started_at, completed_at: central_completed_at)
    end

    describe "#team_managed?" do
      it "is true when the owner shares its sprints and manages them per team" do
        expect(sprint).to be_team_managed
      end

      context "when the owner shares with all projects" do
        let(:sprint_sharing) { Projects::SprintSettings::SHARE_ALL_PROJECTS }

        it { expect(sprint).to be_team_managed }
      end

      context "when the owner manages its sprints centrally" do
        let(:sprint_management) { Projects::SprintSettings::CENTRALLY_MANAGED }

        it { expect(sprint).not_to be_team_managed }
      end

      %w[no_sharing receive_shared].each do |mode|
        context "when the owner stores team managed sprints but is set to #{mode}" do
          let(:sprint_sharing) { mode }

          it { expect(sprint).not_to be_team_managed }
        end
      end

      context "with the team_managed_sprints feature flag inactive", with_flag: { team_managed_sprints: false } do
        it { expect(sprint).not_to be_team_managed }
      end
    end

    describe "#execution_for" do
      let!(:execution) { create(:sprint_execution, sprint:, project: team) }

      it "returns the execution of the given project" do
        expect(sprint.execution_for(team)).to eq(execution)
      end

      it "returns nil when the project has no execution" do
        expect(sprint.execution_for(owner)).to be_nil
      end
    end

    describe "#acting_project" do
      it "is the given project" do
        expect(sprint.acting_project(team)).to eq(team)
      end

      context "when the sprint is centrally managed" do
        let(:sprint_management) { Projects::SprintSettings::CENTRALLY_MANAGED }

        it "is the owner" do
          expect(sprint.acting_project(team)).to eq(owner)
        end
      end
    end

    describe "per project timestamps and status" do
      context "when the project has an active execution" do
        before { create(:sprint_execution, sprint:, project: team, started_at: team_started_at) }

        it "reads them from the execution" do
          expect(sprint.started_at_for(team)).to eq(team_started_at)
          expect(sprint.completed_at_for(team)).to be_nil
          expect(sprint.status_for(team)).to eq("active")
        end
      end

      context "when the project has a completed execution" do
        let(:team_completed_at) { 1.hour.ago.change(usec: 0) }

        before do
          create(:sprint_execution, sprint:, project: team, started_at: team_started_at, completed_at: team_completed_at)
        end

        it "reads them from the execution" do
          expect(sprint.completed_at_for(team)).to eq(team_completed_at)
          expect(sprint.status_for(team)).to eq("completed")
        end
      end

      context "when the project has no execution" do
        it "is in planning in that project regardless of the central state" do
          expect(sprint.started_at_for(team)).to be_nil
          expect(sprint.completed_at_for(team)).to be_nil
          expect(sprint.status_for(team)).to eq("in_planning")
        end
      end

      context "when the sprint is centrally managed" do
        let(:sprint_management) { Projects::SprintSettings::CENTRALLY_MANAGED }

        before { create(:sprint_execution, sprint:, project: team, started_at: team_started_at) }

        it "reads them from the sprint, ignoring executions" do
          expect(sprint.started_at_for(team)).to eq(central_started_at)
          expect(sprint.completed_at_for(team)).to eq(central_completed_at)
          expect(sprint.status_for(team)).to eq("completed")
        end
      end
    end
  end

  describe "#to_s" do
    it "returns the name" do
      expect(sprint.to_s).to eq("Sprint 1")
    end
  end
end
