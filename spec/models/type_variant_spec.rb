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

RSpec.describe TypeVariant do
  shared_let(:bug) { create(:type, name: "Bug", default_status_id: nil) }
  shared_let(:task) { create(:type, name: "Task", default_status_id: nil) }

  let(:aspect) { described_class::DEFAULTS }

  describe "the base variant" do
    it "is created with its type and carries no name" do
      expect(bug.default_variant).to be_present
      expect(bug.default_variant.variant_name).to be_nil
      expect(bug.default_variant).to be_is_default_variant
    end

    it "is the only one a type may have" do
      duplicate = bug.variants.new(is_default_variant: true, variant_name: nil,
                                   workflow: bug.default_variant.workflow,
                                   form_configuration: bug.default_variant.form_configuration)

      expect { duplicate.save(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "is named after the type it configures" do
      expect(bug.default_variant.display_name).to eq("Bug")
      expect(bug.default_variant.composite_name).to eq("Bug")
    end
  end

  describe "#statuses" do
    subject(:statuses) { variant.statuses }

    let!(:global_default) { create(:default_status) }
    let(:workflow_default) { create(:status) }
    let(:variant) { bug.default_variant }

    before { variant.workflow.update!(default_status: workflow_default) }

    it "includes the workflow's default status rather than the global one" do
      expect(statuses).to include(workflow_default)
      expect(statuses).not_to include(global_default)
    end
  end

  describe "#uses_status?" do
    subject(:uses_status) { variant.uses_status?(status) }

    let(:variant) { bug.default_variant }
    let(:workflow_default) { create(:status) }

    before { variant.workflow.update!(default_status: workflow_default) }

    context "with a status of its transitions" do
      let(:status) { create(:status) }

      before { create(:status_transition, workflow: variant.workflow, old_status: status, new_status: workflow_default) }

      it { is_expected.to be(true) }
    end

    context "with its workflow's default status, which no transition uses" do
      let(:status) { workflow_default }

      it { is_expected.to be(true) }
    end

    context "with a status its workflow does not have" do
      let(:status) { create(:status) }

      it { is_expected.to be(false) }
    end
  end

  describe "#default_status" do
    subject(:default_status) { variant.default_status }

    let(:variant) { bug.default_variant }

    before { create(:default_status) }

    context "with a workflow" do
      let(:workflow_default) { create(:status) }

      before { variant.workflow.update!(default_status: workflow_default) }

      it "is the default status of the variant's workflow" do
        expect(default_status).to eq(workflow_default)
      end
    end

    context "without a workflow" do
      before { variant.workflow = nil }

      it "is none, leaving the fallback to its callers" do
        expect(default_status).to be_nil
      end
    end
  end

  describe "a named variant" do
    subject(:variant) { create(:type_variant, type: bug, variant_name: "Hardware") }

    it "is named in its own right, and by its type where both are needed" do
      expect(variant.display_name).to eq("Hardware")
      expect(variant.composite_name).to eq("Bug: Hardware")
    end

    it "takes its identity from the type" do
      expect(variant.name).to eq(bug.name)
      expect(variant.is_milestone).to eq(bug.is_milestone)
    end

    it "requires a name" do
      expect(build(:type_variant, type: bug, variant_name: nil)).not_to be_valid
    end

    it "is unique per type, case-insensitively" do
      variant # the existing "Hardware" it has to collide with

      expect(build(:type_variant, type: bug, variant_name: "hardware")).not_to be_valid
      expect(build(:type_variant, type: task, variant_name: "Hardware")).to be_valid
    end
  end

  describe ".created_by_migration" do
    subject(:authored) { create(:type_variant, type: bug, variant_name: "Hardware") }

    let!(:converted) do
      create(:type_variant, type: bug, variant_name: "Converted", created_by_migration: true)
    end

    it "is false for a variant a user authored" do
      expect(authored).not_to be_created_by_migration
    end

    it "lists only the variants a data migration created" do
      expect(described_class.created_by_migration).to contain_exactly(converted)
    end
  end

  describe "resolving an aspect" do
    let(:base) { bug.default_variant }
    let(:leaf) { create(:type_variant, type: bug, variant_name: "Hardware") }

    it "is itself while it owns the aspect" do
      expect(leaf.owner_of(aspect)).to eq(leaf)
      expect(leaf).not_to be_linked(aspect)
    end

    it "resolves to its type's base while it inherits the aspect" do
      leaf.link!(aspect)

      expect(leaf).to be_linked(aspect)
      expect(leaf.source_for(aspect)).to eq(base)
      expect(leaf.owner_of(aspect)).to eq(base)
    end
  end

  describe "exclusions" do
    let(:aspect) { TypeVariant::FORM_CONFIGURATION }
    let(:leaf) { create(:type_variant, type: bug, variant_name: "Hardware") }

    it "are the variant's own exclusions for the form it shares" do
      link_configuration(leaf, aspect:)
      leaf.update!(form_configuration_excluded_elements: %w[assignee custom_field_7])

      expect(leaf.excluded_elements(aspect)).to match_array(%w[assignee custom_field_7])
    end

    it "report a repeated element once" do
      link_configuration(leaf, aspect:)
      leaf.update!(form_configuration_excluded_elements: %w[assignee assignee])

      expect(leaf.excluded_elements(aspect)).to eq(["assignee"])
    end

    it "are empty for an aspect that cannot be narrowed" do
      leaf.link!(TypeVariant::DEFAULTS)

      expect(leaf.excluded_elements(TypeVariant::DEFAULTS)).to be_empty
    end
  end

  describe "the aspect allowlist" do
    it "accepts every known aspect" do
      described_class::ASPECTS.each do |known|
        expect { described_class.validated_configuration_aspect(known) }.not_to raise_error
      end
    end

    it "refuses anything else" do
      expect { described_class.validated_configuration_aspect("workflows; DROP TABLE types") }
        .to raise_error(ArgumentError)
      expect { described_class.validated_configuration_aspect(:nope) }
        .to raise_error(ArgumentError)
    end
  end

  describe "the excludable aspect allowlist" do
    it "accepts every excludable aspect" do
      described_class::EXCLUDABLE_ASPECTS.each do |excludable|
        expect { described_class.validated_excludable_aspect(excludable) }.not_to raise_error
      end
    end

    it "refuses an aspect that cannot be narrowed" do
      expect { described_class.validated_excludable_aspect(TypeVariant::DEFAULTS) }
        .to raise_error(ArgumentError)
    end

    it "refuses anything else" do
      expect { described_class.validated_excludable_aspect("form_configuration; DROP TABLE types") }
        .to raise_error(ArgumentError)
      expect { described_class.validated_excludable_aspect(:nope) }
        .to raise_error(ArgumentError)
    end
  end

  describe "linked_aspects validation" do
    let(:variant) { create(:type_variant, type: bug, variant_name: "Hardware") }

    it "accepts a known aspect" do
      variant.linked_aspects = [TypeVariant::DEFAULTS]

      expect(variant).to be_valid
    end

    it "rejects an unknown aspect" do
      variant.linked_aspects = ["workflows; DROP TABLE types"]

      expect(variant).not_to be_valid
      expect(variant.errors).to be_added(:linked_aspects, :inclusion)
    end

    it "rejects any linked aspect on the base variant" do
      base = bug.default_variant
      base.linked_aspects = [TypeVariant::DEFAULTS]

      expect(base).not_to be_valid
      expect(base.errors).to be_added(:linked_aspects, :present)
    end
  end

  describe "#work_packages" do
    let(:variant) { create(:type_variant, type: bug, variant_name: "Hardware") }
    let(:applying) { create(:project, types: [bug]) }
    let(:other) { create(:project, types: [bug]) }

    before { applying.project_types.find_by(type: bug).update!(variant:) }

    it "returns its type's work packages in the projects applying it, and no others" do
      mine = create(:work_package, project: applying, type: bug)
      create(:work_package, project: other, type: bug)      # a project not applying this variant
      create(:work_package, project: applying, type: task)  # applying project, different type

      expect(variant.work_packages).to contain_exactly(mine)
    end
  end

  describe "#status_after_change_from" do
    let(:variant) { bug.default_variant }
    let(:in_workflow) { create(:status) }
    let(:outside_workflow) { create(:status) }

    before { create(:workflow, type: bug, old_status: in_workflow, new_status: in_workflow) }

    context "with a default status" do
      let!(:default_status) { create(:default_status) }

      it "keeps a status the variant's workflow knows" do
        expect(variant.status_after_change_from(in_workflow)).to eq(in_workflow)
      end

      it "falls back to the default status for one it does not know" do
        expect(variant.status_after_change_from(outside_workflow)).to eq(default_status)
      end
    end

    context "without a default status" do
      it "falls back to a status of the variant's workflow" do
        expect(variant.status_after_change_from(outside_workflow)).to eq(in_workflow)
      end
    end

    context "without a default status and an empty workflow" do
      let(:variant) { task.default_variant }

      it "has no status to fall back to" do
        expect(variant.status_after_change_from(outside_workflow)).to be_nil
      end
    end
  end

  describe "#migration_targets" do
    let(:variant) { create(:type_variant, type: bug, variant_name: "Hardware") }
    let(:sibling) { create(:type_variant, type: bug, variant_name: "Firmware") }

    it "offers other variants of the same type, including the base, but not itself" do
      expect(variant.migration_targets).to include(sibling, bug.default_variant)
      expect(variant.migration_targets).not_to include(variant)
    end

    it "does not offer variants of another type" do
      onsite = create(:type_variant, type: task, variant_name: "Onsite")

      expect(variant.migration_targets).not_to include(onsite)
    end

    context "when a single project applies it" do
      let(:project) { create(:project, types: [bug]) }
      let(:owned_here) { create(:type_variant, type: bug, variant_name: "Owned here", project_id: project.id) }
      let(:owned_elsewhere) { create(:type_variant, type: bug, variant_name: "Owned elsewhere", project_id: create(:project).id) }

      before { project.project_types.find_by(type: bug).update!(variant:) }

      it "offers a variant owned by that project but not one owned by another" do
        expect(variant.migration_targets).to include(owned_here)
        expect(variant.migration_targets).not_to include(owned_elsewhere)
      end
    end

    context "when several projects apply it" do
      let(:project_a) { create(:project, types: [bug]) }
      let(:project_b) { create(:project, types: [bug]) }
      let(:owned_by_a) { create(:type_variant, type: bug, variant_name: "Owned by A", project_id: project_a.id) }

      before do
        project_a.project_types.find_by(type: bug).update!(variant:)
        project_b.project_types.find_by(type: bug).update!(variant:)
      end

      it "offers only global variants, none owned by a single applying project" do
        expect(variant.migration_targets).to include(sibling)
        expect(variant.migration_targets).not_to include(owned_by_a)
      end
    end
  end

  describe "destroying a variant" do
    shared_let(:role) { create(:project_role) }
    shared_let(:old_status) { create(:status) }
    shared_let(:new_status) { create(:status) }

    let(:type) { create(:type, name: "Throwaway") }
    let(:variant) { type.default_variant }

    before do
      create(:status_transition, type_variant: variant, role:, old_status:, new_status:)
    end

    it "leaves the workflow behind for an admin to reuse or delete" do
      workflow_id = variant.workflow_id

      type.destroy!

      expect(Workflow.where(id: workflow_id)).to be_present
      expect(Workflows::StatusTransition.where(workflow_id:).count).to eq(1)
    end
  end

  describe "#configurable_by?" do
    let(:project) { create(:project) }
    let(:type) { create(:type) }

    it "lets an administrator configure any variant" do
      expect(create(:type_variant, type:)).to be_configurable_by(build_stubbed(:admin))
      expect(create(:project_owned_type_variant, type:, project:)).to be_configurable_by(build_stubbed(:admin))
    end

    # Only the owning project's URL carries the project segment the controllers authorize against,
    # so a variant nobody owns is administration's alone.
    it "refuses a variant no project owns" do
      user = create(:user, member_with_permissions: { project => %i[manage_project_variants] })

      expect(create(:type_variant, type:)).not_to be_configurable_by(user)
    end

    it "lets the owning project's manager configure its own variant" do
      user = create(:user, member_with_permissions: { project => %i[manage_project_variants] })

      expect(create(:project_owned_type_variant, type:, project:)).to be_configurable_by(user)
    end

    it "refuses a manager of another project" do
      elsewhere = create(:project)
      user = create(:user, member_with_permissions: { elsewhere => %i[manage_project_variants] })

      expect(create(:project_owned_type_variant, type:, project:)).not_to be_configurable_by(user)
    end

    it "refuses a member without the permission" do
      user = create(:user, member_with_permissions: { project => %i[manage_types] })

      expect(create(:project_owned_type_variant, type:, project:)).not_to be_configurable_by(user)
    end
  end

  describe "description length" do
    it "accepts a description up to the maximum length" do
      variant = build(:type_variant, type: bug, variant_name: "Hardware",
                                     description: "a" * Type::DESCRIPTION_MAX_LENGTH)

      expect(variant).to be_valid
    end

    it "rejects a description longer than the maximum length" do
      variant = build(:type_variant, type: bug, variant_name: "Hardware",
                                     description: "a" * (Type::DESCRIPTION_MAX_LENGTH + 1))

      expect(variant).not_to be_valid
      expect(variant.errors[:description]).to be_present
    end
  end
end
