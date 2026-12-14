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
  # This spec tests StaleObjectError handling using Rails optimistic locking.
  # By loading the same record twice and modifying one before saving the other,
  # we trigger StaleObjectError due to lock_version mismatch.

  let(:jira) { create(:jira) }
  let(:author) { create(:user) }
  let(:jira_import) do
    create(:jira_import, jira:, author:,
                         projects: [
                           { "id" => "10001", "key" => "PROJA", "name" => "Project A" }
                         ])
  end

  let!(:jira_project_a) do
    create(:jira_project,
           jira_import:,
           origin_id: "10001",
           payload: { "id" => "10001", "key" => "PROJA", "name" => "Project A", "projectKeys" => ["PROJA"] })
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

  let!(:epic_a) do
    create(:jira_issue,
           jira_import:,
           jira_project: jira_project_a,
           origin_id: "100",
           payload: issue_payload(id: "100", key: "PROJA-1", type_id: "10000", epic_child_ids: ["200"]))
  end

  let!(:issue_b) do
    create(:jira_issue,
           jira_import:,
           jira_project: jira_project_a,
           origin_id: "200",
           payload: issue_payload(id: "200", key: "PROJA-2"))
  end

  let!(:op_project_a) { create(:project, identifier: "PROJA", name: "Project A") }

  let!(:wp_epic_a) do
    create(:work_package, project: op_project_a, subject: "Epic A").tap do |wp|
      Import::JiraOpenProjectReference.create!(jira_import:,
                                               jira_entity_class: epic_a.class.to_s,
                                               jira_entity_id: epic_a.id,
                                               op_entity_class: wp.class.to_s,
                                               op_entity_id: wp.id)
    end
  end

  let!(:wp_issue_b) do
    create(:work_package, project: op_project_a, subject: "Issue B").tap do |wp|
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

  describe "StaleObjectError handling" do
    it "retries and succeeds when lock_version changes but record is available" do
      first_attempt = true

      # Intercept find_op_leg to return a stale object on first call for the child
      allow(jira_import).to receive(:find_op_leg).and_wrap_original do |method, jira_entity|
        result = method.call(jira_entity)
        if result&.id == wp_issue_b.id && first_attempt
          first_attempt = false
          # Simulate another process updating the record (incrementing lock_version)
          WorkPackage.where(id: result.id).update_all("lock_version = lock_version + 1")
        end
        result
      end
      allow(Import::JiraImport).to receive(:find).and_return(jira_import)

      expect { described_class.perform_now(jira_import.id, jira_project_a.id) }.not_to raise_error
      expect(wp_issue_b.reload.parent_id).to eq(wp_epic_a.id)
    end

    it "skips setting parent if another process already set it during retry" do
      first_attempt = true

      allow(jira_import).to receive(:find_op_leg).and_wrap_original do |method, jira_entity|
        result = method.call(jira_entity)
        if result&.id == wp_issue_b.id && first_attempt
          first_attempt = false
          # Simulate another process setting the parent and incrementing lock_version
          WorkPackage.where(id: result.id).update_all(parent_id: wp_epic_a.id, lock_version: result.lock_version + 1)
        end
        result
      end
      allow(Import::JiraImport).to receive(:find).and_return(jira_import)

      expect { described_class.perform_now(jira_import.id, jira_project_a.id) }.not_to raise_error
      expect(wp_issue_b.reload.parent_id).to eq(wp_epic_a.id)
    end

    it "raises StaleObjectError after MAX_STALE_RETRIES when contention persists" do
      # Increment lock_version before each update attempt to simulate persistent contention
      # We stub the UpdateService to increment lock_version right before the actual update
      original_update_service_new = WorkPackages::UpdateService.method(:new)
      call_count = 0

      allow(WorkPackages::UpdateService).to receive(:new) do |**args|
        if args[:model]&.id == wp_issue_b.id
          call_count += 1
          # Simulate another process modifying the record just before our update
          WorkPackage.where(id: args[:model].id).update_all("lock_version = lock_version + 1")
        end
        original_update_service_new.call(**args)
      end

      expect do
        described_class.perform_now(jira_import.id, jira_project_a.id)
      end.to raise_error(ActiveRecord::StaleObjectError)

      # Initial attempt + MAX_STALE_RETRIES retries
      expect(call_count).to eq(described_class::MAX_STALE_RETRIES + 1)
    end
  end
end
