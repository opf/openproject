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

RSpec.describe Backlogs::Sprints::ResolveLeftoverService do
  create_shared_association_defaults_for_work_package_factory

  shared_let(:closed_status) { create(:closed_status) }
  shared_let(:project) { create(:project, enabled_module_names: %w[backlogs work_package_tracking]) }
  shared_let(:foreign_project) { create(:project, enabled_module_names: %w[backlogs work_package_tracking]) }

  let(:permissions) { %i[view_work_packages view_sprints manage_sprint_items] }
  let(:user) { create(:user, member_with_permissions: { project => permissions }) }

  let(:leftover_sprint) { create(:sprint, :active, project: foreign_project) }
  let(:target_sprint) { create(:sprint, :active, project:) }

  let!(:first_work_package) { create(:work_package, project:, sprint: leftover_sprint, position: 1) }
  let!(:closed_work_package) do
    create(:work_package, project:, sprint: leftover_sprint, status: closed_status, position: 2)
  end
  let!(:foreign_work_package) { create(:work_package, project: foreign_project, sprint: leftover_sprint) }

  let(:instance) { described_class.new(user:, sprint: leftover_sprint, project:) }

  def project_work_packages
    [first_work_package, closed_work_package].each(&:reload)
  end

  context "when moving to a sprint" do
    let!(:target_work_package) { create(:work_package, project:, sprint: target_sprint, position: 1) }

    subject(:result) { instance.call(action: "move_to_sprint", move_to_sprint_id: target_sprint.id) }

    it "moves all of the project's work packages, open and closed, to the top of the sprint", :aggregate_failures do
      expect(result).to be_success

      expect(project_work_packages.map(&:sprint)).to all(eq(target_sprint))
      expect(target_sprint.work_packages_for(project).to_a)
        .to eq([first_work_package, closed_work_package, target_work_package])
    end

    it "leaves work packages of other projects untouched and resolves the leftover", :aggregate_failures do
      expect(result).to be_success

      expect(foreign_work_package.reload.sprint).to eq(leftover_sprint)
      expect(Sprint.leftover_for(project)).not_to include(leftover_sprint)
    end
  end

  context "when moving to the top of the backlog" do
    let!(:backlog_work_package) { create(:work_package, project:, position: 1) }

    subject(:result) { instance.call(action: "move_to_top_of_backlog") }

    it "moves all of the project's work packages above the existing backlog", :aggregate_failures do
      expect(result).to be_success

      expect(project_work_packages.map(&:sprint)).to all(be_nil)
      expect(WorkPackage.where(project:, sprint: nil, backlog_bucket: nil).order(:position).to_a)
        .to eq([first_work_package, closed_work_package, backlog_work_package])
    end
  end

  context "when moving to the bottom of the backlog" do
    let!(:backlog_work_package) { create(:work_package, project:, position: 1) }

    subject(:result) { instance.call(action: "move_to_bottom_of_backlog") }

    it "moves all of the project's work packages below the existing backlog", :aggregate_failures do
      expect(result).to be_success

      expect(project_work_packages.map(&:sprint)).to all(be_nil)
      expect(WorkPackage.where(project:, sprint: nil, backlog_bucket: nil).order(:position).to_a)
        .to eq([backlog_work_package, first_work_package, closed_work_package])
    end
  end

  context "when the target sprint is a leftover itself" do
    let(:other_leftover_sprint) { create(:sprint, project: foreign_project) }

    before { create(:work_package, project:, sprint: other_leftover_sprint) }

    subject(:result) { instance.call(action: "move_to_sprint", move_to_sprint_id: other_leftover_sprint.id) }

    it "fails without moving anything", :aggregate_failures do
      expect(result).to be_failure
      expect(project_work_packages.map(&:sprint)).to all(eq(leftover_sprint))
    end
  end

  context "with an unknown action" do
    subject(:result) { instance.call(action: "delete_everything") }

    it "fails without moving anything", :aggregate_failures do
      expect(result).to be_failure
      expect(project_work_packages.map(&:sprint)).to all(eq(leftover_sprint))
    end
  end

  context "without the manage_sprint_items permission" do
    let(:permissions) { %i[view_work_packages view_sprints edit_work_packages] }

    subject(:result) { instance.call(action: "move_to_sprint", move_to_sprint_id: target_sprint.id) }

    it "fails without moving anything", :aggregate_failures do
      expect(result).to be_failure
      expect(project_work_packages.map(&:sprint)).to all(eq(leftover_sprint))
    end
  end

  context "with a read-only work package in the leftover sprint", with_ee: %i[readonly_work_packages] do
    let!(:readonly_work_package) do
      create(:work_package, project:, sprint: leftover_sprint, status: create(:status, :readonly), position: 3)
    end

    subject(:result) { instance.call(action: "move_to_sprint", move_to_sprint_id: target_sprint.id) }

    it "moves it along with the others", :aggregate_failures do
      expect(result).to be_success
      expect(readonly_work_package.reload.sprint).to eq(target_sprint)
      expect(project_work_packages.map(&:sprint)).to all(eq(target_sprint))
    end
  end

  context "when a move fails after another one succeeded" do
    before do
      allow(WorkPackages::UpdateService).to receive(:new).and_wrap_original do |new_service, **arguments|
        if arguments[:model] == first_work_package
          instance_double(WorkPackages::UpdateService,
                          call: ServiceResult.failure(message: "Work package could not be moved."))
        else
          new_service.call(**arguments)
        end
      end
    end

    subject(:result) { instance.call(action: "move_to_top_of_backlog") }

    it "fails with the message of the failed move and leaves all work packages in place", :aggregate_failures do
      expect(result).to be_failure
      expect(result.message).to eq("Work package could not be moved.")
      expect(project_work_packages.map(&:sprint)).to all(eq(leftover_sprint))
      expect(leftover_sprint.work_packages_for(project).to_a).to eq([first_work_package, closed_work_package])
    end
  end

  context "when the work package was last changed by the resolving user within the aggregation time",
          with_settings: { journal_aggregation_time_minutes: 5 } do
    let!(:recently_changed_work_package) do
      User.execute_as(user) { create(:work_package, project:, sprint: leftover_sprint, position: 3) }
    end

    subject(:result) { instance.call(action: "move_to_top_of_backlog") }

    it "keeps the journal showing the work package in the leftover sprint", :aggregate_failures do
      expect(result).to be_success

      expect(recently_changed_work_package.journals.reload.order(:version).map { it.data.sprint_id })
        .to eq([leftover_sprint.id, nil])
    end
  end

  context "when the sprint is not a leftover in the project" do
    let(:instance) { described_class.new(user:, sprint: target_sprint, project:) }
    let!(:regular_work_package) { create(:work_package, project:, sprint: target_sprint) }

    subject(:result) { instance.call(action: "move_to_top_of_backlog") }

    it "fails without moving anything", :aggregate_failures do
      expect(result).to be_failure
      expect(regular_work_package.reload.sprint).to eq(target_sprint)
    end
  end

  context "when a work package moves to another project before the locks are taken" do
    let(:other_project) { create(:project, enabled_module_names: %w[backlogs work_package_tracking]) }

    before do
      allow(Backlogs::WorkPackages::BatchMoveLocks).to receive(:new).and_wrap_original do |new_locks, **arguments|
        new_locks.call(**arguments).tap do |locks|
          allow(locks).to receive(:acquire_members).and_wrap_original do |acquire_members, **member_arguments|
            first_work_package.update_columns(project_id: other_project.id)
            acquire_members.call(**member_arguments)
          end
        end
      end
    end

    subject(:result) { instance.call(action: "move_to_top_of_backlog") }

    it "skips that work package and moves the others", :aggregate_failures do
      expect(result).to be_success
      expect(first_work_package.reload).to have_attributes(project: other_project, sprint: leftover_sprint)
      expect(closed_work_package.reload.sprint).to be_nil
    end
  end

  context "when the sprint is completed before the locks are taken" do
    before do
      allow(Backlogs::WorkPackages::BatchMoveLocks).to receive(:new).and_wrap_original do |new_locks, **arguments|
        new_locks.call(**arguments).tap do |locks|
          allow(locks).to receive(:acquire_before_placement).and_wrap_original do |acquire, **lock_arguments|
            leftover_sprint.update_columns(completed_at: Time.current)
            acquire.call(**lock_arguments)
          end
        end
      end
    end

    subject(:result) { instance.call(action: "move_to_top_of_backlog") }

    it "fails without moving anything", :aggregate_failures do
      expect(result).to be_failure
      expect(result.message).to eq("This sprint is no longer in conflict with the sprint sharing settings.")
      expect(project_work_packages.map(&:sprint)).to all(eq(leftover_sprint))
    end
  end

  context "when moving the work packages" do
    subject(:result) { instance.call(action: "move_to_top_of_backlog") }

    it "does not send notifications for the moves", :aggregate_failures do
      project_work_packages
      ActiveJob::Base.queue_adapter.enqueued_jobs.clear

      expect(result).to be_success

      completed_jobs = ActiveJob::Base.queue_adapter.enqueued_jobs.select { it["job_class"] == "Journals::CompletedJob" }
      expect(completed_jobs).not_to be_empty
      expect(completed_jobs.map { it["arguments"].last }).to all(be(false))
    end
  end

  context "when the destination sprint has a lower id than the leftover sprint" do
    shared_let(:earlier_sprint) { create(:sprint, project:) }

    subject(:result) { instance.call(action: "move_to_sprint", move_to_sprint_id: earlier_sprint.id) }

    it "locks both sprints in id order, like batch moves do", :aggregate_failures do
      locked_sprints = []
      allow(OpenProject::Mutex).to receive(:with_advisory_lock_transaction).and_wrap_original do |lock, entry, *args, &block|
        locked_sprints << entry if entry.is_a?(Sprint)
        lock.call(entry, *args, &block)
      end

      expect(result).to be_success
      expect(earlier_sprint.id).to be < leftover_sprint.id
      expect(locked_sprints.uniq.first).to eq(earlier_sprint)
    end
  end
end
