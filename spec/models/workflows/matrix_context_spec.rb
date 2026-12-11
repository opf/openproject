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

RSpec.describe Workflows::MatrixContext do
  shared_let(:variant) { create(:type, default_status_id: nil).default_variant }
  shared_let(:workflow) { variant.workflow }
  shared_let(:role) { create(:project_role) }
  shared_let(:other_role) { create(:project_role) }
  shared_let(:status_a) { create(:status) }
  shared_let(:status_b) { create(:status) }
  shared_let(:status_c) { create(:status) }

  subject(:context) { described_class.new(workflow:, **options) }

  let(:options) { { role_ids: [role.id] } }

  def create_transition(old_status:, new_status:, for_role: role, **flags)
    create(:status_transition, role_id: for_role.id, workflow_id: workflow.id,
                               old_status_id: old_status.id, new_status_id: new_status.id, **flags)
  end

  describe "#default_status" do
    subject(:context) { described_class.new(workflow: Workflow.find(workflow.id), **options) }

    before do
      Workflow.where(id: workflow.id).update_all(default_status_id: nil)
      allow(Status).to receive(:default).and_call_original
    end

    it "is looked up once, however many cells ask for it, while the workflow stores none" do
      3.times { context.default_status }

      expect(Status).to have_received(:default).once
    end
  end

  describe "the workflow's default status" do
    before { workflow.update!(default_status: status_c) }

    describe "#statuses" do
      subject(:statuses) { context.statuses }

      it "is listed for a role without transitions" do
        expect(statuses).to include(status_c)
      end

      context "when the requested statuses leave it out" do
        let(:options) do
          { role_ids: [role.id], status_ids: [status_a.id], displayed_status_ids: [status_a.id, status_c.id] }
        end

        it "is kept" do
          expect(statuses).to contain_exactly(status_a, status_c)
        end
      end

      context "for a read-only matrix of a role without transitions" do
        let(:options) { { role_ids: [role.id], readonly: true } }

        it "is left out" do
          expect(statuses).to be_empty
        end
      end

      %w[author assignee].each do |tab|
        context "on the #{tab} tab of a role without transitions" do
          let(:options) { { tab:, role_ids: [role.id] } }

          it "is left out" do
            expect(statuses).to be_empty
          end
        end
      end
    end

    describe "#removed_displayed_status_ids" do
      subject(:removed_displayed_status_ids) { context.removed_displayed_status_ids }

      let(:options) do
        { role_ids: [role.id], status_ids: [status_a.id], displayed_status_ids: [status_a.id, status_c.id] }
      end

      it "never reports it, even when the requested statuses leave it out" do
        expect(removed_displayed_status_ids).not_to include(status_c.id)
      end
    end

    describe "#added_status_ids" do
      subject(:added_status_ids) { context.added_status_ids }

      context "on a tab that only lacks its mandatory transition" do
        let(:options) { { tab: "author", role_ids: [role.id], status_ids: [status_a.id, status_b.id] } }

        before do
          create_transition(old_status: status_c, new_status: status_c)
          create_transition(old_status: status_a, new_status: status_b, author: true)
        end

        it "does not report it as newly added" do
          expect(added_status_ids).to be_empty
          expect(context).not_to be_status_changes
        end
      end
    end
  end

  describe "#tab" do
    it "defaults to the always tab when none was requested" do
      expect(context.tab).to eq("always")
    end

    it "keeps a known tab" do
      expect(described_class.new(workflow:, tab: "author").tab).to eq("author")
      expect(described_class.new(workflow:, tab: "assignee").tab).to eq("assignee")
    end

    it "falls back to the always tab for anything unrecognized" do
      expect(described_class.new(workflow:, tab: "bogus").tab).to eq("always")
    end
  end

  describe "#roles" do
    it "resolves the requested roles" do
      expect(context.roles).to contain_exactly(role)
    end

    it "falls back to the first eligible role when the workflow has no transitions" do
      expect(described_class.new(workflow:).roles)
        .to contain_exactly(Workflows::StatusTransition.ordered_eligible_roles.first)
    end

    context "with transitions" do
      before do
        create_transition(old_status: status_a, new_status: status_b)
        create_transition(old_status: status_b, new_status: status_c, for_role: other_role, author: true)
      end

      it "defaults to all used roles, including those used only on another tab" do
        expect(described_class.new(workflow:).roles).to contain_exactly(role, other_role)
      end

      it "preserves an explicit selection" do
        expect(context.roles).to contain_exactly(role)
      end

      it "allows explicitly selecting a role without transitions" do
        unused_role = create(:project_role)

        expect(described_class.new(workflow:, role_ids: [unused_role.id]).roles).to contain_exactly(unused_role)
      end

      it "falls back to used roles for invalid role IDs" do
        expect(described_class.new(workflow:, role_ids: [0]).roles).to contain_exactly(role, other_role)
      end

      it "excludes roles used only in other workflows" do
        unused_role = create(:project_role)
        create(:status_transition, workflow: create(:named_workflow), role: unused_role,
                                   old_status: status_a, new_status: status_b)

        expect(described_class.new(workflow:).roles).to contain_exactly(role, other_role)
      end

      it "excludes ineligible roles even when they have transitions" do
        create_transition(old_status: status_a, new_status: status_b, for_role: create(:global_role))

        expect(described_class.new(workflow:).roles).to contain_exactly(role, other_role)
      end
    end
  end

  describe "#used_roles" do
    it "returns each used role once across all transition tabs" do
      create_transition(old_status: status_a, new_status: status_b)
      create_transition(old_status: status_b, new_status: status_c, author: true)
      create_transition(old_status: status_a, new_status: status_c, for_role: other_role, assignee: true)

      expect(context.used_roles).to contain_exactly(role, other_role)
    end
  end

  describe "#explicit_selection?" do
    it "is true for a known tab and eligible roles" do
      expect(described_class.new(workflow:, tab: "author", role_ids: [role.id.to_s, other_role.id.to_s]))
        .to be_explicit_selection
    end

    it "is false without a tab" do
      expect(described_class.new(workflow:, role_ids: [role.id])).not_to be_explicit_selection
    end

    it "is false for an unknown tab" do
      expect(described_class.new(workflow:, tab: "bogus", role_ids: [role.id])).not_to be_explicit_selection
    end

    it "is false without roles" do
      expect(described_class.new(workflow:, tab: "always")).not_to be_explicit_selection
    end

    it "is false when a requested role is not eligible" do
      expect(described_class.new(workflow:, tab: "always", role_ids: [role.id, 0])).not_to be_explicit_selection
    end

    it "is false when no requested role is eligible" do
      expect(described_class.new(workflow:, tab: "always", role_ids: [0])).not_to be_explicit_selection
    end
  end

  describe "#statuses" do
    before { create_transition(old_status: status_a, new_status: status_b) }

    it "spans the statuses the selected roles have transitions for" do
      expect(context.statuses).to contain_exactly(status_a, status_b)
    end

    it "is narrowed to the tab on screen" do
      author_context = described_class.new(workflow:, tab: "author", role_ids: [role.id])

      expect(author_context.statuses).to be_empty
    end

    context "when the status dialog submitted a selection" do
      let(:options) { { role_ids: [role.id], status_ids: [status_a.id, status_c.id] } }

      it "uses the submitted selection instead" do
        expect(context.statuses).to contain_exactly(status_a, status_c)
      end

      it "reports the ones without transitions as newly added" do
        expect(context.added_status_ids).to contain_exactly(status_c.id)
      end

      it "reports that the selection differs from what is saved" do
        expect(context).to be_status_changes
      end
    end

    context "when the submitted selection matches what is saved" do
      let(:options) { { role_ids: [role.id], status_ids: [status_a.id, status_b.id] } }

      it "reports no additions and no changes" do
        expect(context.added_status_ids).to be_empty
        expect(context).not_to be_status_changes
      end
    end

    context "with no selection submitted" do
      it "reports no additions and no changes" do
        expect(context.added_status_ids).to be_empty
        expect(context).not_to be_status_changes
      end
    end
  end

  describe "#workflows" do
    before do
      create_transition(old_status: status_a, new_status: status_b)
      create_transition(old_status: status_b, new_status: status_c, author: true)
      create_transition(old_status: status_a, new_status: status_c, for_role: other_role)
    end

    it "returns only the selected roles' transitions for the tab on screen" do
      expect(context.workflows.map { [it.old_status_id, it.new_status_id] })
        .to contain_exactly([status_a.id, status_b.id])
    end

    it "returns the author transitions on the author tab" do
      author_context = described_class.new(workflow:, tab: "author", role_ids: [role.id])

      expect(author_context.workflows.map { [it.old_status_id, it.new_status_id] })
        .to contain_exactly([status_b.id, status_c.id])
    end

    it "covers every selected role" do
      both = described_class.new(workflow:, role_ids: [role.id, other_role.id])

      expect(both.workflows.map(&:role_id)).to contain_exactly(role.id, other_role.id)
    end
  end

  describe "#readonly?" do
    it "is false unless the caller says otherwise" do
      expect(context).not_to be_readonly
    end

    it "is what the caller passed" do
      expect(described_class.new(workflow:, readonly: true)).to be_readonly
    end
  end
end
