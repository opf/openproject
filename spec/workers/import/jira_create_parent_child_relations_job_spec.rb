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

RSpec.describe Import::JiraCreateParentChildRelationsJob do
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
    set_up_project_for_work_packages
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
      let!(:jira_epic_name_field) do
        create(:jira_field,
               jira_import:,
               origin_id: "customfield_10105",
               payload: {
                 "id" => "customfield_10105",
                 "name" => "Epic Name",
                 "schema" => { "custom" => "com.pyxis.greenhopper.jira:gh-epic-label" }
               })
      end

      let(:epic_issue_payload) do
        {
          "id" => "10500",
          "key" => "DPPP-10",
          "fields" => {
            "customfield_10105" => "Epic Issue",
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

          create_types
          create_project_type_variants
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

        context "when the epic issue type has another name" do
          let(:epic_issue_payload) do
            super().deep_merge("fields" => { "issuetype" => {
                                 "name" => "エピック"
                               } })
          end

          it "finds the epic of this import without looking it up by identifier" do
            allow(WorkPackage).to receive(:find_by_display_id).and_call_original

            create_parent_child_relations

            expect(WorkPackage).not_to have_received(:find_by_display_id)
            expect(WorkPackage.find("DPPP-6").parent_id).to eq(WorkPackage.find("DPPP-10").id)
          end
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
          create_types
          create_project_type_variants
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

      context "when epic child is from a previous import in another project" do
        let!(:jira_epic_issue) do
          payload = epic_issue_payload.deep_dup
          payload["epicChildIds"] = ["10700"]
          create(:jira_issue,
                 jira_import:,
                 origin_id: "10500",
                 jira_project:,
                 payload:)
        end

        let(:other_project) { create(:project, identifier: "OTHERPROJ", name: "Other Project") }

        let(:existing_wp) do
          create(:work_package,
                 subject: "Previously imported work package",
                 project: other_project,
                 origin_source: "jira_data_center",
                 origin_id: "10700",
                 origin_host: jira.url,
                 origin_url: "#{jira.url}/browse/PREV-1")
        end

        before do
          create_types
          create_project_type_variants
          create_work_packages
        end

        context "when cross_project_work_package_relations is enabled",
                with_settings: { cross_project_work_package_relations: true } do
          it "links the existing work package to the epic" do
            existing_wp # create before job runs

            create_parent_child_relations

            existing_wp.reload
            epic_wp = WorkPackage.find("DPPP-10")

            expect(existing_wp.parent_id).to eq(epic_wp.id)
          end
        end

        context "when cross_project_work_package_relations is disabled",
                with_settings: { cross_project_work_package_relations: false } do
          it "does not link the existing work package to the epic and logs a warning" do
            existing_wp # create before job runs
            allow(Rails.logger).to receive(:warn)

            create_parent_child_relations

            existing_wp.reload
            expect(existing_wp.parent_id).to be_nil
            expect(Rails.logger).to have_received(:warn)
              .with(/Skipping cross-project parent-child relation.*cross_project_work_package_relations is disabled/)
          end
        end
      end
    end

    context "when the import is aborting" do
      it "stops iterating and reports the abortion" do
        allow(jira_import).to receive(:in_state?).with(:import_aborting).and_return(true)
        allow(Import::JiraImport).to receive(:find).with(jira_import.id).and_return(jira_import)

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
end
