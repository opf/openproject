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

RSpec.describe Import::JiraCreateParentChildRelationsJob,
               with_settings: { work_packages_identifier: Setting::WorkPackageIdentifier::SEMANTIC } do
  include_context "with a jira demo issue"

  let(:subtask_issue_payload) { JSON.parse(Rails.root.join("spec/fixtures/import/jira/subtask_issue.json").read) }

  let!(:jira_subtask_issue_type) do
    create(:jira_issue_type,
           jira_import:,
           origin_id: "10003",
           payload: { "id" => "10003", "name" => "Sub-task", "subtask" => true })
  end

  let!(:jira_subtask_status) do
    create(:jira_status,
           jira_import:,
           origin_id: "10003",
           payload: { "id" => "10003", "name" => "TO DO" })
  end

  let!(:jira_subtask_priority) do
    create(:jira_priority,
           jira_import:,
           origin_id: "3",
           payload: { "id" => "3", "name" => "Medium" })
  end

  let!(:jira_subtask_issue) do
    create(:jira_issue,
           jira_import:,
           origin_id: "11400",
           jira_project:,
           payload: subtask_issue_payload)
  end

  before do
    create_project_role
    create_project
    create_work_packages
  end

  describe "#perform" do
    context "with subtask parent relationships" do
      it "sets the parent_id on the subtask work package" do
        parent_wp = WorkPackage.find("DPPP-6")
        child_wp = WorkPackage.find("DPPP-7")

        expect(child_wp.parent_id).to be_nil

        create_parent_child_relations

        child_wp.reload
        expect(child_wp.parent_id).to eq(parent_wp.id)
        expect(child_wp.parent).to eq(parent_wp)
      end

      it "keeps the update times of the subtask and its parent from Jira", :aggregate_failures do
        create_parent_child_relations

        expect(WorkPackage.find("DPPP-7").updated_at).to eq(Time.zone.parse(subtask_issue_payload["fields"]["updated"]))
        expect(WorkPackage.find("DPPP-6").updated_at).to eq(Time.zone.parse(jira_issue_payload["fields"]["updated"]))
      end

      it "does not modify work packages without a parent field" do
        parent_wp = WorkPackage.find("DPPP-6")

        create_parent_child_relations

        parent_wp.reload
        expect(parent_wp.parent_id).to be_nil
      end

      it "is idempotent - running twice does not break anything" do
        create_parent_child_relations
        child_wp = WorkPackage.find("DPPP-7")
        parent_id = child_wp.parent_id

        expect { create_parent_child_relations }.not_to raise_error

        child_wp.reload
        expect(child_wp.parent_id).to eq(parent_id)
      end

      context "when the parent Jira issue does not exist" do
        before do
          modified_payload = subtask_issue_payload.deep_dup
          modified_payload["fields"]["parent"]["id"] = "99999"
          jira_subtask_issue.update!(payload: modified_payload)
        end

        it "logs a warning and continues without error" do
          allow(Rails.logger).to receive(:warn)

          expect { create_parent_child_relations }.not_to raise_error

          expect(Rails.logger).to have_received(:warn).with(/Parent Jira issue 99999 not found/)
        end

        it "does not set the parent on the child work package" do
          create_parent_child_relations

          child_wp = WorkPackage.find("DPPP-7")
          expect(child_wp.parent_id).to be_nil
        end
      end
    end

    context "with epic link relationships" do
      let!(:jira_epic_issue_type) do
        create(:jira_issue_type,
               jira_import:,
               origin_id: "10000",
               payload: { "id" => "10000", "name" => "Epic", "subtask" => false })
      end

      let(:epic_issue_payload) do
        {
          "id" => "10500",
          "key" => "DPPP-10",
          "fields" => {
            "summary" => "Epic Issue",
            "issuetype" => { "id" => "10000", "name" => "Epic" },
            "status" => { "id" => "3", "name" => "In Progress" },
            "priority" => { "id" => "1", "name" => "Highest" },
            "created" => "2026-03-12T12:16:54.000+0000",
            "updated" => "2026-03-12T12:16:54.000+0000"
          },
          "changelog" => { "histories" => [] }
        }
      end

      let(:jira_epic_link_field) do
        create(:jira_field,
               jira_import:,
               origin_id: "customfield_10100",
               payload: {
                 "id" => "customfield_10100",
                 "name" => "Epic Link",
                 "schema" => { "custom" => "com.pyxis.greenhopper.jira:gh-epic-link" }
               })
      end

      context "when issue has an epic link field" do
        let!(:jira_epic_issue) do
          create(:jira_issue,
                 jira_import:,
                 origin_id: "10500",
                 jira_project:,
                 payload: epic_issue_payload)
        end

        before do
          jira_epic_link_field
          modified_payload = jira_issue_payload.deep_dup
          modified_payload["fields"]["customfield_10100"] = "DPPP-10"
          modified_payload["fields"]["parent"] = nil
          jira_issue.update!(payload: modified_payload)

          modified_subtask_payload = subtask_issue_payload.deep_dup
          modified_subtask_payload["fields"]["parent"] = nil
          jira_subtask_issue.update!(payload: modified_subtask_payload)

          create_work_packages
        end

        it "sets the epic as parent" do
          create_parent_child_relations

          child_wp = WorkPackage.find("DPPP-6")
          epic_wp = WorkPackage.find("DPPP-10")

          expect(child_wp.parent_id).to eq(epic_wp.id)
        end

        it "does not override subtask parent with epic link" do
          modified_subtask_payload = subtask_issue_payload.deep_dup
          modified_subtask_payload["fields"]["customfield_10100"] = "DPPP-10"
          jira_subtask_issue.update!(payload: modified_subtask_payload)

          create_parent_child_relations

          child_wp = WorkPackage.find("DPPP-7")
          parent_wp = WorkPackage.find("DPPP-6")

          expect(child_wp.parent_id).to eq(parent_wp.id)
        end
      end

      context "when epic has children via epicChildIds" do
        let(:child_issue_payload) do
          {
            "id" => "10600",
            "key" => "DPPP-11",
            "fields" => {
              "summary" => "Child of Epic",
              "issuetype" => { "id" => "10004", "name" => "Bug" },
              "status" => { "id" => "3", "name" => "In Progress" },
              "priority" => { "id" => "1", "name" => "Highest" },
              "created" => "2026-03-12T12:16:54.000+0000",
              "updated" => "2026-03-12T12:16:54.000+0000"
            },
            "changelog" => { "histories" => [] }
          }
        end

        let!(:jira_epic_issue) do
          payload = epic_issue_payload.deep_dup
          payload["epicChildIds"] = ["10600"]
          create(:jira_issue,
                 jira_import:,
                 origin_id: "10500",
                 jira_project:,
                 payload:)
        end

        let!(:jira_child_issue) do
          create(:jira_issue,
                 jira_import:,
                 origin_id: "10600",
                 jira_project:,
                 payload: child_issue_payload)
        end

        before do
          create_work_packages
        end

        it "links children to epic using epicChildIds" do
          create_parent_child_relations

          child_wp = WorkPackage.find("DPPP-11")
          epic_wp = WorkPackage.find("DPPP-10")

          expect(child_wp.parent_id).to eq(epic_wp.id)
        end

        it "does not override existing parent when linking via epicChildIds" do
          modified_child_payload = child_issue_payload.deep_dup
          modified_child_payload["fields"]["parent"] = { "id" => "10405", "key" => "DPPP-6" }
          jira_child_issue.update!(payload: modified_child_payload)
          create_work_packages

          create_parent_child_relations

          child_wp = WorkPackage.find("DPPP-11")
          parent_wp = WorkPackage.find("DPPP-6")

          expect(child_wp.parent_id).to eq(parent_wp.id)
        end
      end

      context "when epic child is from a previous import" do
        let!(:jira_epic_issue) do
          payload = epic_issue_payload.deep_dup
          payload["epicChildIds"] = ["10700"]
          create(:jira_issue,
                 jira_import:,
                 origin_id: "10500",
                 jira_project:,
                 payload:)
        end

        before do
          create_work_packages
        end

        it "links the existing work package to the epic" do
          op_project = jira_import.find_op_leg(jira_project)
          existing_wp = create(:work_package,
                               subject: "Previously imported work package",
                               project: op_project,
                               origin_source: "jira_data_center",
                               origin_id: "10700",
                               origin_host: jira.url,
                               origin_url: "#{jira.url}/browse/PREV-1")

          create_parent_child_relations

          existing_wp.reload
          epic_wp = WorkPackage.find("DPPP-10")

          expect(existing_wp.parent_id).to eq(epic_wp.id)
        end
      end
    end

    context "when the import is aborting" do
      before do
        # rubocop:disable-next RSpec/AnyInstance
        allow_any_instance_of(Import::JiraImport)
          .to receive(:in_state?).with(:import_aborting).and_return(true)
      end

      it "stops iterating and reports the abortion" do
        expect { create_parent_child_relations }.to raise_error(Import::ProgressableJob::AbortionError)
      end
    end
  end

  describe "#progress" do
    subject(:job) { described_class.new(jira_import.id, jira_project.id) }

    context "when no cursor is set" do
      it "returns zeros" do
        expect(job.progress).to eq({ current: 0, total: 0, percentage: 0 })
      end
    end

    context "when there are issues" do
      let!(:jira_subtask_issue2) do
        payload = subtask_issue_payload.deep_dup
        payload["id"] = "11401"
        payload["key"] = "DPPP-8"
        create(:jira_issue,
               jira_import:,
               origin_id: "11401",
               jira_project:,
               payload:)
      end

      it "calculates progress based on cursor position" do
        jira_import.set_job_cursor(job, jira_subtask_issue.id)

        progress = job.progress
        expect(progress[:total]).to eq(3)
        expect(progress[:current]).to eq(2)
      end

      it "returns 100% when all issues are processed" do
        jira_import.set_job_cursor(job, jira_subtask_issue2.id)

        progress = job.progress
        expect(progress[:percentage]).to eq(100.0)
      end
    end
  end

  describe "concurrency", :aggregate_failures do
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
    let(:concurrent_jira_import) do
      create(:jira_import, jira:, author:,
                           projects: [
                             { "id" => "10001", "key" => "PROJA", "name" => "Project A" },
                             { "id" => "10002", "key" => "PROJB", "name" => "Project B" }
                           ])
    end

    let!(:concurrent_jira_project_a) do
      create(:jira_project,
             jira_import: concurrent_jira_import,
             origin_id: "10001",
             payload: { "id" => "10001", "key" => "PROJA", "name" => "Project A", "projectKeys" => ["PROJA"] })
    end

    let!(:concurrent_jira_project_b) do
      create(:jira_project,
             jira_import: concurrent_jira_import,
             origin_id: "10002",
             payload: { "id" => "10002", "key" => "PROJB", "name" => "Project B", "projectKeys" => ["PROJB"] })
    end

    let!(:concurrent_jira_epic_type) do
      create(:jira_issue_type,
             jira_import: concurrent_jira_import,
             origin_id: "10000",
             payload: { "id" => "10000", "name" => "Epic", "subtask" => false })
    end

    let!(:concurrent_jira_task_type) do
      create(:jira_issue_type,
             jira_import: concurrent_jira_import,
             origin_id: "10001",
             payload: { "id" => "10001", "name" => "Task", "subtask" => false })
    end

    let!(:concurrent_jira_status) do
      create(:jira_status,
             jira_import: concurrent_jira_import,
             origin_id: "3",
             payload: { "id" => "3", "name" => "In Progress" })
    end

    let!(:concurrent_jira_priority) do
      create(:jira_priority,
             jira_import: concurrent_jira_import,
             origin_id: "1",
             payload: { "id" => "1", "name" => "Highest" })
    end
    # Both epics claim the same child (ISSUE-B with origin_id "200")
    let!(:concurrent_epic_a) do
      create(:jira_issue,
             jira_import: concurrent_jira_import,
             jira_project: concurrent_jira_project_a,
             origin_id: "100",
             payload: concurrent_issue_payload(id: "100", key: "PROJA-1", type_id: "10000", epic_child_ids: ["200"]))
    end
    let!(:concurrent_epic_b) do
      create(:jira_issue,
             jira_import: concurrent_jira_import,
             jira_project: concurrent_jira_project_b,
             origin_id: "201",
             payload: concurrent_issue_payload(id: "201", key: "PROJB-2", type_id: "10000", epic_child_ids: ["200"]))
    end
    let!(:concurrent_issue_b) do
      create(:jira_issue,
             jira_import: concurrent_jira_import,
             jira_project: concurrent_jira_project_b,
             origin_id: "200",
             payload: concurrent_issue_payload(id: "200", key: "PROJB-1"))
    end
    let!(:concurrent_op_project_a) { create(:project, identifier: "PROJA", name: "Project A") }
    let!(:concurrent_op_project_b) { create(:project, identifier: "PROJB", name: "Project B") }
    let!(:concurrent_wp_epic_a) do
      create(:work_package, project: concurrent_op_project_a, subject: "Epic A").tap do |wp|
        Import::JiraOpenProjectReference.create!(jira_import: concurrent_jira_import,
                                                 jira_entity_class: concurrent_epic_a.class.to_s,
                                                 jira_entity_id: concurrent_epic_a.id,
                                                 op_entity_class: wp.class.to_s,
                                                 op_entity_id: wp.id)
      end
    end
    let!(:concurrent_wp_epic_b) do
      create(:work_package, project: concurrent_op_project_b, subject: "Epic B").tap do |wp|
        Import::JiraOpenProjectReference.create!(jira_import: concurrent_jira_import,
                                                 jira_entity_class: concurrent_epic_b.class.to_s,
                                                 jira_entity_id: concurrent_epic_b.id,
                                                 op_entity_class: wp.class.to_s,
                                                 op_entity_id: wp.id)
      end
    end
    let!(:concurrent_wp_issue_b) do
      create(:work_package, project: concurrent_op_project_b, subject: "Issue B").tap do |wp|
        Import::JiraOpenProjectReference.create!(jira_import: concurrent_jira_import,
                                                 jira_entity_class: concurrent_issue_b.class.to_s,
                                                 jira_entity_id: concurrent_issue_b.id,
                                                 op_entity_class: wp.class.to_s,
                                                 op_entity_id: wp.id)
      end
    end

    def concurrent_issue_payload(id:, key:, type_id: "10001", epic_child_ids: nil)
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

    describe "when both jobs try to set parent on the same work package" do
      before do
        # Ensure system user exists before spawning threads
        User.system
      end

      it "handles StaleObjectError with retry when both threads update simultaneously" do
        errors = []
        threads = []
        barrier = Concurrent::CyclicBarrier.new(2)

        # Intercept set_parent to synchronize both threads
        # rubocop:disable-next RSpec/AnyInstance
        allow_any_instance_of(described_class).to receive(:set_parent).and_wrap_original do |method, child_wp, parent_wp|
          # Both threads wait here until they're both ready to call set_parent
          barrier.wait
          method.call(child_wp, parent_wp)
        end

        threads << Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do
            described_class.perform_now(concurrent_jira_import.id, concurrent_jira_project_a.id)
          end
        rescue StandardError => e
          errors << "Project A job: #{e.class} - #{e.message}"
        end

        threads << Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do
            described_class.perform_now(concurrent_jira_import.id, concurrent_jira_project_b.id)
          end
        rescue StandardError => e
          errors << "Project B job: #{e.class} - #{e.message}"
        end

        threads.each(&:join)

        expect(errors).to be_empty, "Expected no errors but got: #{errors.join('; ')}"

        concurrent_wp_issue_b.reload
        expect(concurrent_wp_issue_b.parent_id).to be_in([concurrent_wp_epic_a.id, concurrent_wp_epic_b.id])
      end
    end

    describe "retry limit" do
      it "raises StaleObjectError after MAX_STALE_RETRIES attempts when contention persists" do
        retry_count = 0

        # Simulate persistent contention: always raise StaleObjectError
        # rubocop:disable-next RSpec/AnyInstance
        allow_any_instance_of(WorkPackages::UpdateService).to receive(:call).and_wrap_original do |_method, **_args|
          retry_count += 1
          raise ActiveRecord::StaleObjectError.new(concurrent_wp_issue_b, :update)
        end

        expect do
          described_class.perform_now(concurrent_jira_import.id, concurrent_jira_project_a.id)
        end.to raise_error(ActiveRecord::StaleObjectError)

        # Initial attempt + MAX_STALE_RETRIES retries
        expect(retry_count).to eq(described_class::MAX_STALE_RETRIES + 1)
      end
    end
  end
end
