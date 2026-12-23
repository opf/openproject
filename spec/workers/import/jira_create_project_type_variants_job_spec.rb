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

RSpec.describe Import::JiraCreateProjectTypeVariantsJob do
  include_context "with a jira demo issue"

  let(:project) { Project.find_by!(identifier: jira_project_key) }
  let(:type) { Type.find_by!(name: "Bug") }
  let(:role) { Role.find_by!(name: "JiraMember") }
  let(:existing_type) { nil }
  let(:project_variant) { TypeVariant.owned_by(project).find_by!(type:) }

  before do
    existing_type
    add_workflow_statuses("10004", "To Do" => "new", "Done" => "done")
    create_project_role
    create_statuses
    create_types
    create_project
  end

  def transitions_of(workflow)
    workflow.status_transitions.where(role:).pluck(:old_status_id, :new_status_id)
  end

  describe "#perform" do
    it "gives the project its own variant of the types its issues use, with all transitions between their statuses" do
      create(:status, name: "Unrelated")

      described_class.perform_now(jira_import.id, jira_project.id)

      status_ids = Status.where(name: ["In Progress", "To Do", "Done"]).pluck(:id)
      expect(project.type_variant(type)).to eq(project_variant)
      expect(transitions_of(project_variant.workflow)).to match_array(status_ids.product(status_ids))
      expect(transitions_of(type.default_variant.workflow)).to be_empty
    end

    context "when the type existed before the import" do
      let(:existing_type) { create(:type, name: "Bug") }
      let(:type_default_status) { type.default_variant.workflow.default_status }

      it "starts the project's workflow in the first To Do status from Jira and keeps the type's default" do
        expect { described_class.perform_now(jira_import.id, jira_project.id) }
          .not_to change { type.default_variant.workflow.reload.default_status }

        expect(project_variant.workflow.default_status).to have_attributes(name: "To Do")
      end

      it "keeps the type's default status, with transitions, when all statuses from Jira are read-only",
         with_ee: %i[readonly_work_packages] do
        Status.where(name: ["In Progress", "To Do", "Done"]).update_all(is_readonly: true)

        described_class.perform_now(jira_import.id, jira_project.id)

        expect(project_variant.workflow.default_status).to eq(type_default_status)
        expect(transitions_of(project_variant.workflow))
          .to include([type_default_status.id, Status.find_by!(name: "To Do").id])
      end
    end

    context "when an issue has a resolution" do
      let(:jira_issue_payload) { super().tap { it["fields"]["resolution"] = { "name" => "Fixed" } } }

      it "allows the transitions to and from the status with the resolution" do
        described_class.perform_now(jira_import.id, jira_project.id)

        expect(project_variant.workflow.statuses.map(&:name))
          .to contain_exactly("In Progress - Fixed", "To Do", "Done")
      end
    end

    context "when it runs again" do
      before { described_class.perform_now(jira_import.id, jira_project.id) }

      it "keeps the variant and doesn't duplicate its transitions" do
        expect { described_class.perform_now(jira_import.id, jira_project.id) }
          .to not_change(TypeVariant, :count)
          .and(not_change { transitions_of(project_variant.workflow).size })
      end
    end

    context "when another project of the import uses another type" do
      before do
        other_jira_project = create(:jira_project, jira_import:, payload: jira_project_payload)
        payload = jira_issue_payload.deep_dup.tap { |p| p["fields"]["issuetype"] = { "id" => "10005", "name" => "Epic" } }
        create(:jira_issue, jira_import:, origin_id: "10407", jira_project: other_jira_project, payload:)
        create(:jira_issue_type, jira_import:, origin_id: "10005", payload: { "id" => "10005", "name" => "Epic" })
        create_types
      end

      it "leaves that type out of the project" do
        described_class.perform_now(jira_import.id, jira_project.id)

        expect(TypeVariant.owned_by(project).map(&:type)).to eq([type])
      end
    end

    context "when the type no longer allows project-specific variants" do
      before { type.update!(allow_project_variants: false) }

      it "fails without creating a variant" do
        expect { described_class.perform_now(jira_import.id, jira_project.id) }
          .to raise_error(/allow project-specific variants/)
          .and not_change(TypeVariant, :count)
      end
    end
  end
end
