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

RSpec.describe Status do
  let(:stubbed_status) { build_stubbed(:status) }

  describe "default status" do
    context "when default exists" do
      let!(:status) { create(:default_status) }

      it "returns that one" do
        expect(described_class.default).to eq(status)
      end

      it "can not be set read only (Regression #33750)", with_ee: %i[readonly_work_packages] do
        status.is_readonly = true
        expect(status.save).to be false
        expect(status.errors[:is_readonly]).to include(I18n.t("activerecord.errors.models.status.readonly_default_exlusive"))
      end

      it "is removed from the existing default status upon creation of a new one" do
        new_default = create(:status)
        new_default.is_default = true
        new_default.save

        expect(status.reload)
          .not_to be_is_default
      end
    end

    context "when it is the default status of a workflow", with_ee: %i[readonly_work_packages] do
      subject(:save) { status.save }

      let!(:status) { create(:status) }

      before do
        create(:named_workflow, default_status: status)
        status.is_readonly = true
      end

      it "can not be set read only" do
        expect(save).to be false
        expect(status.errors[:is_readonly]).to include("cannot be set while the status is the default of a workflow.")
      end
    end

    context "for a new read-only status while a workflow stores no default", with_ee: %i[readonly_work_packages] do
      subject(:status) { described_class.new(name: "Locked", is_readonly: true) }

      before { create(:named_workflow).update_column(:default_status_id, nil) }

      it { is_expected.to be_valid }
    end

    it "is not true by default" do
      status = described_class.new name: "Status"

      expect(status)
        .not_to be_is_default
    end
  end

  describe ".visible" do
    subject { described_class.visible(user) }

    let!(:status) { create(:status) }
    let(:user) { create(:user) }
    let(:permissions) { %i[view_work_packages] }

    before do
      create(:member, user:, roles: [create(:project_role, permissions: permissions)])
    end

    it "returns the same statuses as all" do
      expect(subject.to_a).to match_array(described_class.all.to_a)
    end

    context "when the user has the wrong permission" do
      let(:permissions) { %i[view_wikis] }

      it "returns no statuses" do
        expect(subject.to_a).to be_empty
      end
    end
  end

  describe "#is_readonly" do
    let!(:status) { build(:status, is_readonly: true) }

    context "when EE enabled", with_ee: %i[readonly_work_packages] do
      it "is still marked read only" do
        expect(status.is_readonly).to be_truthy
        expect(status).to be_is_readonly
      end
    end

    context "when EE no longer enabled", with_ee: false do
      it "is still marked read only" do
        expect(status.is_readonly).to be_falsey
        expect(status).not_to be_is_readonly

        # But DB attribute is still correct to keep the state
        # whenever user reactivates
        expect(status.read_attribute(:is_readonly)).to be_truthy
      end
    end
  end

  describe "#cache_key_with_version" do
    it "updates when the updated_at field changes" do
      old_cache_key = stubbed_status.cache_key_with_version

      stubbed_status.updated_at = Time.zone.now

      expect(stubbed_status.cache_key_with_version)
        .not_to eql old_cache_key
    end
  end

  describe "#destroy" do
    it "is refused while work packages use the status" do
      status = create(:work_package).status

      expect(status.destroy).to be(false)
      expect(status.errors.full_messages).to contain_exactly("1 work package still uses it.")
      expect(described_class).to exist(status.id)
    end

    context "when it is the default status of a workflow" do
      subject(:destroy) { status.destroy }

      let!(:status) { create(:status) }

      before { create(:named_workflow, default_status: status) }

      it "is refused" do
        expect(destroy).to be(false)
        expect(status.errors.full_messages)
          .to contain_exactly("Unable to delete a status that is the default of a workflow. " \
                              "Choose another default for those workflows first.")
        expect(described_class.exists?(status.id)).to be(true)
      end
    end

    context "when it is the default status of a workflow and skipping callbacks" do
      subject(:delete) { status.delete }

      let!(:status) { create(:status) }

      before { create(:named_workflow, default_status: status) }

      it "is refused by the database" do
        expect { delete }.to raise_error(ActiveRecord::StatementInvalid, /violates RESTRICT/)
      end
    end

    it "cleans up the workflows" do
      workflow = create(:workflow)

      expect { workflow.old_status.destroy }
        .to change { Workflows::StatusTransition.exists?(id: workflow.id) }
              .from(true)
              .to(false)
    end
  end

  describe ".workflow_counts" do
    let(:status) { create(:status) }
    let(:other_status) { create(:status) }

    it "returns an empty hash when given no statuses" do
      expect(described_class.workflow_counts([])).to eq({})
    end

    it "omits a status no workflow transition references" do
      expect(described_class.workflow_counts([status])).to eq({})
    end

    it "counts a workflow referencing the status as the old status" do
      create(:status_transition, old_status: status)

      expect(described_class.workflow_counts([status])).to eq(status.id => 1)
    end

    it "counts a workflow referencing the status as the new status" do
      create(:status_transition, new_status: status)

      expect(described_class.workflow_counts([status])).to eq(status.id => 1)
    end

    it "counts a workflow once even when several of its transitions touch the status" do
      workflow = create(:named_workflow)
      create(:status_transition, workflow:, old_status: status, new_status: other_status)
      create(:status_transition, workflow:, old_status: other_status, new_status: status)

      expect(described_class.workflow_counts([status])).to eq(status.id => 1)
    end

    it "counts each distinct workflow that references the status" do
      create(:status_transition, old_status: status)
      create(:status_transition, new_status: status)

      expect(described_class.workflow_counts([status])).to eq(status.id => 2)
    end

    it "counts each requested status without leaking the transition's other end" do
      create(:status_transition, old_status: status, new_status: other_status)

      expect(described_class.workflow_counts([status])).to eq(status.id => 1)
      expect(described_class.workflow_counts([status, other_status]))
        .to eq(status.id => 1, other_status.id => 1)
    end

    it "counts a workflow whose default the status is, without transitions" do
      create(:named_workflow, default_status: status)

      expect(described_class.workflow_counts([status])).to eq(status.id => 1)
    end

    it "counts a workflow once when the status is both its default and in its transitions" do
      workflow = create(:named_workflow, default_status: status)
      create(:status_transition, workflow:, old_status: status, new_status: other_status)

      expect(described_class.workflow_counts([status])).to eq(status.id => 1)
    end
  end

  describe ".default_workflow_counts" do
    let(:status) { create(:status) }

    it "returns an empty hash when given no statuses" do
      expect(described_class.default_workflow_counts([])).to eq({})
    end

    it "counts the workflows whose default the status is" do
      create_list(:named_workflow, 2, default_status: status)

      expect(described_class.default_workflow_counts([status])).to eq(status.id => 2)
    end

    it "ignores workflows whose transitions merely reference the status" do
      create(:status_transition, old_status: status)

      expect(described_class.default_workflow_counts([status])).to eq({})
    end
  end

  describe "#workflow_count" do
    let(:status) { create(:status) }

    it "counts a workflow whose default the status is" do
      create(:named_workflow, default_status: status)
      create(:status_transition, new_status: status)

      expect(status.workflow_count).to eq(2)
    end
  end
end
