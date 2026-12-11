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

RSpec.describe Import::JiraCreateParentChildRelationsJob, "concurrency",
               with_settings: { work_packages_identifier: Setting::WorkPackageIdentifier::SEMANTIC } do
  # This spec tests that StaleObjectError is handled when two parallel jobs
  # try to update the same work package (e.g., both epics claim the same child).
  #
  # Scenario:
  # - Project A has EPIC-A claiming ISSUE-B as child
  # - Project B has EPIC-B also claiming ISSUE-B as child
  # - When both jobs run in parallel, one will get StaleObjectError
  #
  # Expected behavior: The job handles StaleObjectError gracefully by retrying,
  # and the second attempt skips since parent_id is already set.

  let(:jira) { create(:jira) }
  let(:author) { create(:user) }
  let(:jira_import) do
    create(:jira_import, jira:, author:,
                         projects: [
                           { "id" => "10001", "key" => "PROJA", "name" => "Project A" },
                           { "id" => "10002", "key" => "PROJB", "name" => "Project B" }
                         ])
  end

  let!(:jira_project_a) do
    create(:jira_project,
           jira_import:,
           origin_id: "10001",
           payload: { "id" => "10001", "key" => "PROJA", "name" => "Project A", "projectKeys" => ["PROJA"] })
  end

  let!(:jira_project_b) do
    create(:jira_project,
           jira_import:,
           origin_id: "10002",
           payload: { "id" => "10002", "key" => "PROJB", "name" => "Project B", "projectKeys" => ["PROJB"] })
  end

  let!(:jira_epic_type) do
    create(:jira_issue_type,
           jira_import:,
           origin_id: "10000",
           payload: { "id" => "10000", "name" => "Epic", "subtask" => false })
  end

  let!(:jira_task_type) do
    create(:jira_issue_type,
           jira_import:,
           origin_id: "10001",
           payload: { "id" => "10001", "name" => "Task", "subtask" => false })
  end

  let!(:jira_status) do
    create(:jira_status,
           jira_import:,
           origin_id: "3",
           payload: { "id" => "3", "name" => "In Progress" })
  end

  let!(:jira_priority) do
    create(:jira_priority,
           jira_import:,
           origin_id: "1",
           payload: { "id" => "1", "name" => "Highest" })
  end

  # Both epics claim the same child (ISSUE-B with origin_id "200")
  let!(:epic_a) do
    create(:jira_issue,
           jira_import:,
           jira_project: jira_project_a,
           origin_id: "100",
           payload: issue_payload(id: "100", key: "PROJA-1", type_id: "10000", epic_child_ids: ["200"]))
  end

  let!(:epic_b) do
    create(:jira_issue,
           jira_import:,
           jira_project: jira_project_b,
           origin_id: "201",
           payload: issue_payload(id: "201", key: "PROJB-2", type_id: "10000", epic_child_ids: ["200"]))
  end

  let!(:issue_b) do
    create(:jira_issue,
           jira_import:,
           jira_project: jira_project_b,
           origin_id: "200",
           payload: issue_payload(id: "200", key: "PROJB-1"))
  end

  let!(:op_project_a) { create(:project, identifier: "PROJA", name: "Project A") }
  let!(:op_project_b) { create(:project, identifier: "PROJB", name: "Project B") }

  let!(:wp_epic_a) do
    create(:work_package, project: op_project_a, subject: "Epic A").tap do |wp|
      Import::JiraOpenProjectReference.create!(jira_import:,
                                               jira_entity_class: epic_a.class.to_s,
                                               jira_entity_id: epic_a.id,
                                               op_entity_class: wp.class.to_s,
                                               op_entity_id: wp.id)
    end
  end

  let!(:wp_epic_b) do
    create(:work_package, project: op_project_b, subject: "Epic B").tap do |wp|
      Import::JiraOpenProjectReference.create!(jira_import:,
                                               jira_entity_class: epic_b.class.to_s,
                                               jira_entity_id: epic_b.id,
                                               op_entity_class: wp.class.to_s,
                                               op_entity_id: wp.id)
    end
  end

  let!(:wp_issue_b) do
    create(:work_package, project: op_project_b, subject: "Issue B").tap do |wp|
      Import::JiraOpenProjectReference.create!(jira_import:,
                                               jira_entity_class: issue_b.class.to_s,
                                               jira_entity_id: issue_b.id,
                                               op_entity_class: wp.class.to_s,
                                               op_entity_id: wp.id)
    end
  end

  def issue_payload(id:, key:, type_id: "10001", epic_child_ids: nil)
    payload = {
      "id" => id,
      "key" => key,
      "fields" => {
        "summary" => "Issue #{key}",
        "issuetype" => { "id" => type_id },
        "status" => { "id" => "3" },
        "priority" => { "id" => "1" },
        "created" => "2026-01-01T12:00:00.000+0000",
        "updated" => "2026-01-01T12:00:00.000+0000"
      },
      "changelog" => { "histories" => [] }
    }
    payload["epicChildIds"] = epic_child_ids if epic_child_ids
    payload
  end

  describe "when both jobs try to set parent on the same work package", :aggregate_failures do
    before do
      # Ensure system user exists before spawning threads
      User.system
    end

    def run_jobs_concurrently(job_a, job_b)
      errors = []
      barrier = Concurrent::CyclicBarrier.new(2)

      stub_set_parent_with_barrier(job_a, barrier)
      stub_set_parent_with_barrier(job_b, barrier)

      threads = [
        spawn_job_thread(job_a, jira_project_a, errors),
        spawn_job_thread(job_b, jira_project_b, errors)
      ]
      threads.each(&:join)

      errors
    end

    def stub_set_parent_with_barrier(job, barrier)
      allow(job).to receive(:set_parent).and_wrap_original do |method, child_wp, parent_wp|
        barrier.wait
        method.call(child_wp, parent_wp)
      end
    end

    def spawn_job_thread(job, jira_project, errors)
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          job.perform(jira_import.id, jira_project.id)
        end
      rescue StandardError => e
        errors << "#{jira_project.payload['name']} job: #{e.class} - #{e.message}"
      end
    end

    it "handles StaleObjectError with retry when both threads update simultaneously" do
      job_a = described_class.new(jira_import.id, jira_project_a.id)
      job_b = described_class.new(jira_import.id, jira_project_b.id)

      errors = run_jobs_concurrently(job_a, job_b)

      expect(errors).to be_empty, "Expected no errors but got: #{errors.join('; ')}"
      expect(wp_issue_b.reload.parent_id).to be_in([wp_epic_a.id, wp_epic_b.id])
    end
  end

  describe "retry limit", :aggregate_failures do
    it "raises StaleObjectError after MAX_STALE_RETRIES attempts when contention persists" do
      retry_count = 0

      update_service_double = instance_double(WorkPackages::UpdateService)
      allow(WorkPackages::UpdateService).to receive(:new).and_return(update_service_double)
      allow(update_service_double).to receive(:with_state).and_return(update_service_double)
      allow(update_service_double).to receive(:call) do
        retry_count += 1
        raise ActiveRecord::StaleObjectError.new(wp_issue_b, :update)
      end

      expect do
        described_class.perform_now(jira_import.id, jira_project_a.id)
      end.to raise_error(ActiveRecord::StaleObjectError)

      # Initial attempt + MAX_STALE_RETRIES retries
      expect(retry_count).to eq(described_class::MAX_STALE_RETRIES + 1)
    end
  end
end
