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

RSpec.describe Import::JiraCreateWorkflowTransitionsJob do
  shared_let(:role) { create(:project_role, name: "JiraMember") }
  shared_let(:jira_import) { create(:jira_import, jira: create(:jira), author: create(:user)) }

  let(:type) { create(:type) }
  let(:other_type) { create(:type) }
  let(:project) { create(:project) }
  let(:workflow) { create(:named_workflow) }
  let(:type_variant) { create(:project_owned_type_variant, type:, project:, workflow:) }

  before do
    create_list(:status, 3)
    create(:project_type, project:, type: type, variant: type_variant)
    create(:project_type, project:, type: other_type)
    create_reference(type, jira_entity_class: "Import::JiraIssueType")
    create_reference(project, jira_entity_class: "Import::JiraProject")
    create_reference(workflow)
  end

  def transitions_of(workflow)
    workflow.status_transitions.where(role:).pluck(:old_status_id, :new_status_id)
  end

  def create_reference(record, jira_entity_class: nil, uses_existing: false)
    create(:jira_open_project_reference, jira_import:,
                                         op_entity_class: record.class.name,
                                         op_entity_id: record.id,
                                         jira_entity_class:,
                                         uses_existing:)
  end

  describe "#perform" do
    it "allows the JiraMember role every transition between all statuses on the import's created workflows" do
      allow(OpenProject::Mutex).to receive(:with_advisory_lock_transaction).and_call_original

      described_class.perform_now(jira_import.id)

      status_ids = Status.pluck(:id)
      expect(transitions_of(workflow)).to match_array(status_ids.product(status_ids))
      expect(OpenProject::Mutex).to have_received(:with_advisory_lock_transaction)
        .with(workflow).once
    end

    it "leaves the base variant's workflow alone" do
      described_class.perform_now(jira_import.id)

      expect(transitions_of(type.default_variant.workflow)).to be_empty
    end

    it "leaves the workflows of other used types alone" do
      described_class.perform_now(jira_import.id)

      expect(transitions_of(other_type.default_variant.workflow)).to be_empty
    end

    context "when it runs again" do
      before { described_class.perform_now(jira_import.id) }

      it "doesn't duplicate the transitions" do
        expect { described_class.perform_now(jira_import.id) }
          .not_to change { transitions_of(workflow).size }
      end
    end

    context "with another project using the type" do
      let(:other_project) { create(:project) }
      let(:other_workflow) { create(:named_workflow) }

      before do
        variant = create(:project_owned_type_variant, project: other_project, type: type, workflow: other_workflow)
        create(:project_type, project: other_project, type: type, variant:)
      end

      it "leaves the other project's workflow alone" do
        described_class.perform_now(jira_import.id)
        expect(transitions_of(other_workflow)).to be_empty
      end
    end

    context "with another imported project that has the type's default variant" do
      let(:other_project) { create(:project) }

      before do
        create(:project_type, project: other_project, type:)
        create_reference(other_project, jira_entity_class: "Import::JiraProject")
      end

      it "leaves the default variant's workflow alone" do
        described_class.perform_now(jira_import.id)
        expect(transitions_of(type.default_variant.workflow)).to be_empty
      end
    end

    context "with a workflow reused by the import" do
      let(:reused_workflow) { create(:named_workflow) }

      before { create_reference(reused_workflow, uses_existing: true) }

      it "leaves the workflow alone" do
        described_class.perform_now(jira_import.id)
        expect(transitions_of(reused_workflow)).to be_empty
      end
    end
  end
end
