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

require "rails_helper"

RSpec.describe Backlogs::Sprints::StartService do
  shared_let(:type_task) { create(:type_task) }
  shared_let(:status1) { create(:status) }
  shared_let(:status2) { create(:status) }
  let(:project) { create(:project, types: [type_task]) }
  let(:sprint_status) { :in_planning }
  let(:sprint) { create(:sprint, sprint_status, project:) }
  let(:user) { create(:admin) }
  let(:instance) { described_class.new(user:, model: sprint) }

  subject(:result) { instance.call(send_notifications: false) }

  before do
    create(:workflow, type: type_task, old_status: status1, new_status: status2, role: create(:project_role))
  end

  context "when no task board exists yet" do
    it "creates the board and starts the sprint", :aggregate_failures, :freeze_time do
      expect(result).to be_success
      expect(sprint.reload).to be_active
      expect(sprint.started_at).to equal_time_without_usec(Time.zone.now)
      expect(sprint.task_board_for(project)).to be_present
    end
  end

  context "when persisting" do
    it "locks the project for the whole operation" do
      allow(OpenProject::Mutex)
        .to receive(:with_advisory_lock_transaction)
        .with(project)
        .and_call_original

      expect(result).to be_success
      expect(OpenProject::Mutex).to have_received(:with_advisory_lock_transaction).with(project)
    end
  end

  context "when a task board already exists" do
    let!(:existing_board) { create(:board_grid_with_query, project:, linked: sprint) }

    it "starts the sprint without creating another board", :aggregate_failures, :freeze_time do
      expect { result }.not_to change(Boards::Grid, :count)
      expect(result).to be_success
      expect(sprint.reload).to be_active
      expect(sprint.started_at).to equal_time_without_usec(Time.zone.now)
      expect(sprint.task_board_for(project)).to eq(existing_board)
    end
  end

  context "when a task board exists for another project" do
    let!(:other_project) { create(:project) }
    let!(:other_board) { create(:board_grid_with_query, project: other_project, linked: sprint) }

    it "creates a board for the sprint project", :aggregate_failures, :freeze_time do
      expect { result }.to change(Boards::Grid, :count).by(1)
      expect(result).to be_success
      expect(sprint.reload).to be_active
      expect(sprint.started_at).to equal_time_without_usec(Time.zone.now)
      expect(sprint.task_board_for(project)).to be_present
      expect(sprint.task_board_for(project)).not_to eq(other_board)
      expect(sprint.task_board_for(other_project)).to eq(other_board)
    end
  end

  context "when board creation fails" do
    let(:service_result) { ServiceResult.failure(message: "something went wrong") }
    let(:service) { instance_double(Boards::SprintTaskBoardCreateService, call: service_result) }

    before do
      allow(Boards::SprintTaskBoardCreateService)
        .to receive(:new)
        .with(user: User.system)
        .and_return(service)
    end

    it "returns failure and leaves the sprint in planning", :aggregate_failures do
      expect(result).not_to be_success
      expect(sprint.reload).to be_in_planning
      expect(sprint.started_at).to be_nil
      expect(sprint.task_board_for(project)).to be_nil
    end
  end

  context "when the sprint has no start date" do
    let(:sprint) { create(:sprint, project:, start_date: nil) }

    it "fails contract validation without activating the sprint", :aggregate_failures do
      expect(result).not_to be_success
      expect(result.errors.symbols_for(:base)).to include(:dates_required)
      expect(sprint.reload).to be_in_planning
    end
  end

  context "when the sprint has no finish date" do
    let(:sprint) { create(:sprint, project:, finish_date: nil) }

    it "fails contract validation without activating the sprint", :aggregate_failures do
      expect(result).not_to be_success
      expect(result.errors.symbols_for(:base)).to include(:dates_required)
      expect(sprint.reload).to be_in_planning
    end
  end

  context "when the sprint's finish date is in the past" do
    let(:sprint) { create(:sprint, project:, start_date: 2.weeks.ago.to_date, finish_date: Date.yesterday) }

    it "fails contract validation without activating the sprint", :aggregate_failures do
      expect(result).not_to be_success
      expect(result.errors.symbols_for(:status)).to include(:finish_date_in_past)
      expect(result.message)
        .to eq("Status cannot be started as long as the planned finish date is in the past.")
      expect(sprint.reload).to be_in_planning
    end
  end

  context "when another active sprint exists in the project" do
    let!(:active_sprint) { create(:sprint, :active, project:) }

    it "fails contract validation without creating a board", :aggregate_failures do
      expect(result).not_to be_success
      expect(result.errors.symbols_for(:status)).to include(:only_one_active_sprint_allowed)
      expect(sprint.reload).to be_in_planning
      expect(sprint.task_board_for(project)).to be_nil
    end

    context "and the project allows multiple active sprints" do
      let(:project) do
        create(:project, types: [type_task],
                         sprint_sharing: "no_sharing",
                         allow_multiple_active_sprints: true)
      end

      it "creates a board for the sprint project", :aggregate_failures do
        expect { result }.to change(Boards::Grid, :count).by(1)
        expect(result).to be_success
        expect(sprint.reload).to be_active
        expect(sprint.task_board_for(project)).to be_present
      end
    end
  end

  context "when the model's uniqueness check catching an update race condition" do
    before do
      # With the project locked for the whole service call (see service_context),
      # StartContract#validate_only_one_active_sprint can no longer be raced in
      # practice. This simulates the model-level backstop still catching a conflict
      # that appears right before persist, e.g. if this service were ever bypassed.
      allow(instance).to receive(:persist).and_wrap_original do |original, *args|
        create(:sprint, :active, project:)
        original.call(*args)
      end
    end

    it "fails gracefully instead of raising", :aggregate_failures do
      expect { result }.not_to raise_error

      expect(result).not_to be_success
      expect(result.errors.symbols_for(:status)).to include(:only_one_active_sprint_allowed)
      expect(sprint.reload).to be_in_planning
    end
  end

  context "when the sprint is already active" do
    let(:sprint_status) { :active }

    it "fails contract validation", :aggregate_failures do
      expect(result).not_to be_success
      expect(result.errors.symbols_for(:status)).to include(:must_be_in_planning)
      expect(sprint.reload).to be_active
    end
  end

  context "when the sprint is already completed" do
    let(:sprint_status) { :completed }

    it "fails contract validation", :aggregate_failures do
      expect(result).not_to be_success
      expect(result.errors.symbols_for(:status)).to include(:must_be_in_planning)
      expect(sprint.reload).to be_completed
    end
  end

  context "when the user lacks permission" do
    let(:user) { create(:user) }

    it "fails contract validation", :aggregate_failures do
      expect(result).not_to be_success
      expect(result.errors.symbols_for(:base)).to include(:error_unauthorized)
      expect(sprint.reload).to be_in_planning
    end
  end

  context "when the sprint source shares with all projects" do
    let(:project) { create(:project, sprint_sharing: "share_all_projects", types: [type_task]) }
    let!(:receiving_project) { create(:project, sprint_sharing: "receive_shared", types: [type_task]) }

    it "creates boards for both owning and receiving projects", :aggregate_failures do
      expect { result }.to change(Boards::Grid, :count).by(2)
      expect(result).to be_success
      expect(sprint.reload).to be_active
      expect(sprint.task_board_for(project)).to be_present
      expect(sprint.task_board_for(receiving_project)).to be_present
    end
  end

  context "when the user cannot manage boards in a receiving project" do
    let(:project) { create(:project, sprint_sharing: "share_all_projects", types: [type_task]) }
    let!(:receiving_project) { create(:project, sprint_sharing: "receive_shared", types: [type_task]) }
    let(:user) do
      create(:user, member_with_permissions: { project => [:start_complete_sprint] })
    end

    it "still succeeds because boards are created as the system user", :aggregate_failures do
      expect(result).to be_success
      expect(sprint.reload).to be_active
      expect(sprint.task_board_for(project)).to be_present
      expect(sprint.task_board_for(receiving_project)).to be_present
    end
  end

  context "when work packages exist in an additional project" do
    let!(:receiving_project) { create(:project, types: [type_task]) }

    before do
      create(:work_package, project: receiving_project, type: type_task, sprint:)
    end

    it "creates boards for both owning and work package projects", :aggregate_failures do
      expect { result }.to change(Boards::Grid, :count).by(2)
      expect(result).to be_success
      expect(sprint.reload).to be_active
      expect(sprint.task_board_for(project)).to be_present
      expect(sprint.task_board_for(receiving_project)).to be_present
    end
  end

  context "when the sprints are team managed", with_flag: { team_managed_sprints: true } do
    let(:project) do
      create(:project, types: [type_task],
                       sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                       sprint_management: Projects::SprintSettings::TEAM_MANAGED)
    end
    let!(:team) do
      create(:project, parent: project, types: [type_task], sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED)
    end
    let!(:other_team) do
      create(:project, parent: project, types: [type_task], sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED)
    end
    let(:instance) { described_class.new(user:, model: sprint, project: team) }

    it "starts the sprint for the given project only", :aggregate_failures, :freeze_time do
      expect(result).to be_success

      sprint.reload
      expect(sprint).to be_in_planning
      expect(sprint.executions.map { [it.project_id, it.started_at, it.completed_at] })
        .to contain_exactly([team.id, equal_time_without_usec(Time.zone.now), nil])
      expect(sprint.status_for(team)).to eq("active")
      expect(sprint.status_for(other_team)).to eq("in_planning")
    end

    it "shows the start on the given sprint without reloading it" do
      expect(result).to be_success
      expect(sprint.status_for(team)).to eq("active")
    end

    it "creates a task board for the given project only", :aggregate_failures do
      expect { result }.to change(Boards::Grid, :count).by(1)
      expect(sprint.task_board_for(team)).to be_present
      expect(sprint.task_board_for(project)).to be_nil
      expect(sprint.task_board_for(other_team)).to be_nil
    end

    it "locks the given project for the whole operation" do
      allow(OpenProject::Mutex)
        .to receive(:with_advisory_lock_transaction)
        .and_call_original

      expect(result).to be_success
      expect(OpenProject::Mutex).to have_received(:with_advisory_lock_transaction).with(team)
      expect(OpenProject::Mutex).not_to have_received(:with_advisory_lock_transaction).with(project)
    end

    context "when a task board already exists for the project" do
      let!(:existing_board) { create(:board_grid_with_query, project: team, linked: sprint) }

      it "starts the sprint without creating another board", :aggregate_failures do
        expect { result }.not_to change(Boards::Grid, :count)
        expect(result).to be_success
        expect(sprint.status_for(team)).to eq("active")
      end
    end

    context "when the project already runs another sprint" do
      before { create(:sprint_execution, sprint: create(:sprint, project:), project: team) }

      it "fails contract validation without starting or creating a board", :aggregate_failures do
        expect { result }.not_to change(Boards::Grid, :count)
        expect(result).not_to be_success
        expect(result.errors.symbols_for(:status)).to include(:only_one_active_sprint_allowed)
        expect(sprint.executions.reload).to be_empty
      end
    end

    context "when the execution's uniqueness check catches a race condition" do
      before do
        allow(instance).to receive(:persist).and_wrap_original do |original, *args|
          create(:sprint_execution, sprint: create(:sprint, project:), project: team)
          original.call(*args)
        end
      end

      it "fails gracefully instead of raising", :aggregate_failures do
        expect { result }.not_to raise_error

        expect(result).not_to be_success
        expect(result.errors.symbols_for(:status)).to include(:only_one_active_sprint_allowed)
        expect(sprint.executions.reload).to be_empty
      end
    end

    context "when board creation fails" do
      let(:service) do
        instance_double(Boards::SprintTaskBoardCreateService, call: ServiceResult.failure(message: "something went wrong"))
      end

      before do
        allow(Boards::SprintTaskBoardCreateService).to receive(:new).with(user: User.system).and_return(service)
      end

      it "returns failure without starting the sprint", :aggregate_failures do
        expect(result).not_to be_success
        expect(sprint.executions.reload).to be_empty
      end
    end
  end
end
