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

  let(:subtask_issue_payload) do
    issue_payload(id: "11400", key: "DPPP-7", type_id: "10003", type_name: "Sub-task",
                  "parent" => { "id" => "10405", "key" => "DPPP-6" })
  end
  let!(:jira_subtask_issue) { stage_issue(subtask_issue_payload) }

  def issue_payload(id:, key:, type_id:, type_name:, **fields)
    {
      "id" => id,
      "key" => key,
      "fields" => {
        "summary" => key,
        "issuetype" => { "id" => type_id, "name" => type_name },
        "status" => { "id" => "3", "name" => "In Progress" },
        "created" => "2026-03-12T12:16:54.000+0000",
        "updated" => "2026-03-12T12:16:54.000+0000",
        **fields
      },
      "changelog" => { "histories" => [] }
    }
  end

  def stage_issue(payload)
    create(:jira_issue, jira_import:, jira_project:, origin_id: payload["id"], payload:)
  end

  def stage_issue_type(id, name, subtask: false)
    create(:jira_issue_type, jira_import:, origin_id: id, payload: { "id" => id, "name" => name, "subtask" => subtask })
  end

  def stage_field(id, schema)
    create(:jira_field, jira_import:, origin_id: id, payload: { "id" => id, "schema" => { "custom" => schema } })
  end

  before do
    stage_issue_type("10003", "Sub-task", subtask: true)
    set_up_project_for_work_packages
    create_work_packages
  end

  describe "#perform" do
    context "with subtask parent relationships" do
      it "sets the parent of the subtask and leaves work packages without a parent field alone", :aggregate_failures do
        create_parent_child_relations

        parent_wp = WorkPackage.find("DPPP-6")
        expect(WorkPackage.find("DPPP-7").parent_id).to eq(parent_wp.id)
        expect(parent_wp.parent_id).to be_nil
      end

      it "keeps the update times of the subtask and its parent from Jira", :aggregate_failures do
        create_parent_child_relations

        expect(WorkPackage.find("DPPP-7").updated_at).to eq(Time.zone.parse(subtask_issue_payload["fields"]["updated"]))
        expect(WorkPackage.find("DPPP-6").updated_at).to eq(Time.zone.parse(jira_issue_payload["fields"]["updated"]))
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
        let(:subtask_issue_payload) { super().deep_merge("fields" => { "parent" => { "id" => "99999" } }) }

        it "logs a warning and leaves the subtask without a parent", :aggregate_failures do
          allow(Rails.logger).to receive(:warn)

          expect { create_parent_child_relations }.not_to raise_error

          expect(Rails.logger).to have_received(:warn).with(/Parent Jira issue 99999 not found/)
          expect(WorkPackage.find("DPPP-7").parent_id).to be_nil
        end
      end
    end

    context "with epic link relationships" do
      let(:jira_issue_payload) { super().deep_merge("fields" => { "customfield_10100" => "DPPP-10", "parent" => nil }) }
      let(:subtask_issue_payload) { super().deep_merge("fields" => { "parent" => nil }) }
      let(:epic_issue_payload) do
        issue_payload(id: "10500", key: "DPPP-10", type_id: "10000", type_name: "Epic", "customfield_10105" => "Epic Issue")
      end
      let(:child_issue_payload) { issue_payload(id: "10600", key: "DPPP-11", type_id: "10004", type_name: "Bug") }

      before do
        stage_issue_type("10000", "Epic")
        stage_field("customfield_10105", "com.pyxis.greenhopper.jira:gh-epic-label")
        stage_field("customfield_10100", "com.pyxis.greenhopper.jira:gh-epic-link")
        stage_issue(epic_issue_payload.merge("epicChildIds" => %w[10600 10700]))
        stage_issue(child_issue_payload)
        create_types
        create_project_type_variants
        create_work_packages
      end

      it "sets the epic as parent of an issue with an epic link" do
        create_parent_child_relations

        child_wp = WorkPackage.find("DPPP-6")
        epic_wp = WorkPackage.find("DPPP-10")

        expect(child_wp.parent_id).to eq(epic_wp.id)
      end

      it "links children to epic using epicChildIds" do
        create_parent_child_relations

        child_wp = WorkPackage.find("DPPP-11")
        epic_wp = WorkPackage.find("DPPP-10")

        expect(child_wp.parent_id).to eq(epic_wp.id)
      end

      context "when the subtask also has an epic link" do
        let(:subtask_issue_payload) do
          super().deep_merge("fields" => { "parent" => { "id" => "10405", "key" => "DPPP-6" },
                                           "customfield_10100" => "DPPP-10" })
        end

        it "does not override subtask parent with epic link" do
          create_parent_child_relations

          child_wp = WorkPackage.find("DPPP-7")
          parent_wp = WorkPackage.find("DPPP-6")

          expect(child_wp.parent_id).to eq(parent_wp.id)
        end
      end

      context "when the child already has a parent" do
        let(:child_issue_payload) { super().deep_merge("fields" => { "parent" => { "id" => "10405", "key" => "DPPP-6" } }) }

        it "does not override existing parent when linking via epicChildIds" do
          create_parent_child_relations

          child_wp = WorkPackage.find("DPPP-11")
          parent_wp = WorkPackage.find("DPPP-6")

          expect(child_wp.parent_id).to eq(parent_wp.id)
        end
      end

      context "when the epic issue type has another name" do
        let(:epic_issue_payload) { super().deep_merge("fields" => { "issuetype" => { "name" => "エピック" } }) }

        it "finds the epic of this import without looking it up by identifier" do
          allow(WorkPackage).to receive(:find_by_display_id).and_call_original

          create_parent_child_relations

          expect(WorkPackage).not_to have_received(:find_by_display_id)
          expect(WorkPackage.find("DPPP-6").parent_id).to eq(WorkPackage.find("DPPP-10").id)
        end
      end

      context "when epic child is from a previous import in another project" do
        let(:other_project) { create(:project, identifier: "OTHERPROJ", name: "Other Project") }
        let(:origin_host) { jira.url }
        let!(:existing_wp) do
          create(:work_package,
                 project: other_project,
                 origin_source: "jira_data_center",
                 origin_id: "10700",
                 origin_host:,
                 origin_url: "#{origin_host}/browse/PREV-1")
        end

        it "links the existing work package to the epic when cross-project relations are enabled",
           with_settings: { cross_project_work_package_relations: true } do
          create_parent_child_relations
          epic_wp = WorkPackage.find("DPPP-10")
          expect(existing_wp.reload.parent_id).to eq(epic_wp.id)
        end

        it "does not link the existing work package and logs a warning when cross-project relations are disabled",
           with_settings: { cross_project_work_package_relations: false } do
          allow(Rails.logger).to receive(:warn)
          create_parent_child_relations
          expect(existing_wp.reload.parent_id).to be_nil
          expect(Rails.logger).to have_received(:warn)
            .with(/Skipping cross-project parent-child relation.*cross_project_work_package_relations is disabled/)
        end

        context "when the issue is from another Jira instance" do
          let(:origin_host) { "https://other-jira.example.com" }

          it "does not link anything", with_settings: { cross_project_work_package_relations: true } do
            create_parent_child_relations
            expect(existing_wp.reload.parent_id).to be_nil
          end
        end
      end

      context "when the epic is from a previous import of another project",
              with_settings: { cross_project_work_package_relations: true } do
        let(:existing_epic) do
          create(:work_package,
                 origin_source: "jira_data_center",
                 origin_id: "10900",
                 origin_host:,
                 origin_url: "#{origin_host}/browse/something")
        end
        let(:jira_issue_payload) { super().deep_merge("fields" => { "customfield_10100" => existing_epic.identifier }) }
        let(:origin_host) { jira.url }

        it "links the issue to the existing epic" do
          create_parent_child_relations
          expect(WorkPackage.find("DPPP-6").parent_id).to eq(existing_epic.id)
        end

        context "when the epic is from another Jira instance" do
          let(:origin_host) { "https://other-jira.example.com" }

          it "does not link anything" do
            create_parent_child_relations
            expect(WorkPackage.find("DPPP-6").parent_id).to be_nil
          end
        end
      end
    end

    it "stops iterating and reports the abortion when the import is aborting" do
      allow(jira_import).to receive(:in_state?).with(:import_aborting).and_return(true)
      allow(Import::JiraImport).to receive(:find).with(jira_import.id).and_return(jira_import)

      expect { create_parent_child_relations }.to raise_error(Import::ProgressableJob::AbortionError)
    end
  end

  describe "#progress" do
    subject(:job) { described_class.new(jira_import.id, jira_project.id) }

    it "returns zeros when no cursor is set" do
      expect(job.progress).to eq({ current: 0, total: 0, percentage: 0 })
    end

    context "when there are issues" do
      let(:payload) { issue_payload(id: "11401", key: "DPPP-8", type_id: "10003", type_name: "Sub-task") }

      before { stage_issue(payload) }

      it "calculates progress based on cursor position" do
        jira_import.set_job_cursor(job, jira_subtask_issue.id)

        expect(job.progress).to eq({ current: 2, total: 3, percentage: 66.67 })
      end
    end
  end
end
