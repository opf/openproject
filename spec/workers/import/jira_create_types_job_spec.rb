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

RSpec.describe Import::JiraCreateTypesJob do
  include_context "with a jira demo issue"

  let(:references) { Import::JiraOpenProjectReference.where(jira_import:, op_entity_class: "Type") }

  def created_default_status = Type.find_by!(name: "Bug").default_variant.workflow.default_status

  describe "the default status of a new type" do
    it "gives the type's workflow the first status of Jira's To Do category as default" do
      add_workflow_statuses("10004", "Backlog" => "new", "Done" => "done")
      create_statuses

      described_class.perform_now(jira_import.id)

      expect(created_default_status).to have_attributes(name: "Backlog")
    end

    it "falls back to another status of the type without one of Jira's To Do category" do
      create_statuses

      described_class.perform_now(jira_import.id)

      expect(created_default_status).to have_attributes(name: "In Progress")
    end

    context "when a reopened issue in Jira's To Do status still has a resolution" do
      let(:jira_issue_payload) do
        super().tap { it["fields"].merge!("status" => jira_status_payload, "resolution" => { "name" => "Fixed" }) }
      end
      let(:jira_status_payload) { { "id" => "3", "name" => "To Do", "statusCategory" => { "key" => "new" } } }

      it "uses the status without the resolution" do
        jira_status.update!(payload: jira_status_payload)
        jira_import.update!(selected: { "workflow_status_ids" => { jira_project_id => { "10004" => ["3"] } } })
        create_statuses

        described_class.perform_now(jira_import.id)

        expect(created_default_status).to have_attributes(name: "To Do")
      end
    end

    context "when the only status the issues use is read-only in OpenProject", with_ee: %i[readonly_work_packages] do
      before { create(:status, name: "In Progress", is_readonly: true) }

      it "uses a status of the Jira workflow that no issue has" do
        add_workflow_statuses("10004", "Done" => "done")
        create_statuses

        described_class.perform_now(jira_import.id)

        expect(created_default_status).to have_attributes(name: "Done")
      end

      it "raises an error when the workflow has no other status" do
        create_statuses

        expect { described_class.perform_now(jira_import.id) }.to raise_error(
          a_string_starting_with('Cannot create the type "Bug": every status of its Jira workflow ("In Progress") is read-only')
        )
      end
    end
  end

  describe "#perform" do
    before { create_statuses }

    it "creates a type per jira issue type the issues use and references it with its jira issue type" do
      expect { described_class.perform_now(jira_import.id) }.to change(Type, :count).by(1)

      expect(references.map { [it.op_leg.name, it.jira_leg, it.uses_existing] }).to eq([["Bug", jira_issue_type, false]])
    end

    it "creates nothing new when the import is run again" do
      described_class.perform_now(jira_import.id)

      expect { described_class.perform_now(jira_import.id) }
        .to not_change(Type, :count).and(not_change { references.pluck(:uses_existing) })
    end

    context "when the reference cannot be written" do
      before do
        allow(Import::JiraOpenProjectReference).to receive(:insert_all).and_raise("reference write failed")
      end

      it "rolls the type back" do
        expect { described_class.perform_now(jira_import.id) }.to raise_error("reference write failed")

        expect(Type.where(name: "Bug")).to be_empty
      end
    end

    context "when only another import's issues use a jira issue type" do
      let(:other_jira_import) { create(:jira_import, jira:, author:) }

      before do
        create(:jira_issue_type, jira_import:, origin_id: "10005", payload: { "id" => "10005", "name" => "Epic" })
        payload = jira_issue_payload.deep_dup.tap { |p| p["fields"]["issuetype"] = { "id" => "10005", "name" => "Epic" } }
        create(:jira_issue, jira_import: other_jira_import, origin_id: "10407", jira_project:, payload:)
      end

      it "does not create it" do
        described_class.perform_now(jira_import.id)

        expect(Type.where(name: "Epic")).to be_empty
      end
    end

    context "when a type with the same name already exists in a different case" do
      let!(:existing_type) { create(:type, name: "BUG") }

      it "reuses it and references it as pre-existing" do
        expect { described_class.perform_now(jira_import.id) }.not_to change(Type, :count)

        expect(references.map { [it.op_leg, it.uses_existing] }).to eq([[existing_type, true]])
      end
    end

    context "when the existing type does not allow project-specific variants" do
      before { create(:type, name: "Bug", allow_project_variants: false) }

      it "raises an error asking to allow them" do
        expect { described_class.perform_now(jira_import.id) }
          .to raise_error('The type "Bug" does not allow project-specific variants. ' \
                          "Allow them in the type's settings, then retry the import.")
      end
    end
  end
end
