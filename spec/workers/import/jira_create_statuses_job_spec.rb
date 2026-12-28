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

RSpec.describe Import::JiraCreateStatusesJob do
  include_context "with a jira demo issue"

  let(:references) { Import::JiraOpenProjectReference.where(jira_import:, op_entity_class: "Status") }

  describe "#perform" do
    it "creates a status per jira status the issues use, in the matching category, and references it" do
      expect { described_class.perform_now(jira_import.id) }.to change(Status, :count).by(1)

      expect(Status.last.category).to eq("in_progress")
      expect(references.map { [it.op_leg.name, it.jira_leg, it.uses_existing] })
        .to eq([["In Progress", jira_status, false]])
    end

    it "creates nothing new when the import is run again" do
      described_class.perform_now(jira_import.id)

      expect { described_class.perform_now(jira_import.id) }
        .to not_change(Status, :count).and(not_change { references.pluck(:uses_existing) })
    end

    context "when a status with the same name already exists in a different case" do
      let!(:existing_status) { create(:status, name: "IN PROGRESS") }

      it "reuses it and references it as pre-existing" do
        expect { described_class.perform_now(jira_import.id) }.not_to change(Status, :count)

        expect(references.map { [it.op_leg, it.uses_existing] }).to eq([[existing_status, true]])
      end
    end

    context "when two jira statuses differ only in case" do
      before do
        create(:jira_status, jira_import:, origin_id: "10001", payload: { "id" => "10001", "name" => "IN PROGRESS" })
        payload = jira_issue_payload.deep_dup.tap do |p|
          p["id"] = "10406"
          p["key"] = "DPPP-7"
          p["fields"]["status"] = p["fields"]["status"].merge("id" => "10001", "name" => "IN PROGRESS")
        end
        create(:jira_issue, jira_import:, origin_id: "10406", jira_project:, payload:)
      end

      it "creates one status, named after the jira status with the lowest id" do
        expect { described_class.perform_now(jira_import.id) }.to change(Status, :count).by(1)

        expect(references.map { [it.op_leg.name, it.jira_leg] }).to eq([["In Progress", jira_status]])
      end
    end

    context "when Jira status category is 'new'" do
      let(:jira_issue_payload) do
        super().tap { |payload| payload["fields"]["status"]["statusCategory"]["key"] = "new" }
      end

      it "creates status with to_do category" do
        described_class.perform_now(jira_import.id)

        expect(Status.last.category).to eq("to_do")
      end
    end

    context "when Jira status category is 'done'" do
      let(:jira_issue_payload) do
        super().tap { |payload| payload["fields"]["status"]["statusCategory"]["key"] = "done" }
      end

      it "creates status with closed category" do
        described_class.perform_now(jira_import.id)

        expect(Status.last.category).to eq("closed")
        expect(Status.last).to be_closed
      end
    end

    context "when Jira status category is 'undefined'" do
      let(:jira_issue_payload) do
        super().tap { |payload| payload["fields"]["status"]["statusCategory"]["key"] = "undefined" }
      end

      it "creates status with nil category" do
        described_class.perform_now(jira_import.id)

        expect(Status.last.category).to be_nil
      end
    end

    context "when issues of a status have different resolutions" do
      let(:jira_issue_payload) do
        super().tap do |payload|
          payload["fields"]["status"]["name"] = "Done"
          payload["fields"]["resolution"] = { "name" => "Fixed" }
        end
      end

      before do
        payload = jira_issue_payload.deep_dup.tap do |p|
          p["id"] = "10406"
          p["key"] = "DPPP-7"
          p["fields"]["resolution"] = { "name" => "Won't Fix" }
        end
        create(:jira_issue, jira_import:, origin_id: "10406", jira_project:, payload:)
      end

      it "creates a status per resolution" do
        described_class.perform_now(jira_import.id)

        expect(references.map { [it.op_leg.name, it.jira_leg] })
          .to contain_exactly(["Done - Fixed", jira_status], ["Done - Won't Fix", jira_status])
      end

      context "when the import is configured to exclude resolution fields" do
        let(:jira) { create(:jira, exclude_resolution_fields: true) }

        it "creates the status once, without the resolution" do
          expect { described_class.perform_now(jira_import.id) }.to change(Status, :count).by(1)

          expect(Status.last.name).to eq("Done")
        end
      end
    end
  end
end
