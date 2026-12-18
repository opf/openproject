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

RSpec.describe WorkPackages::UpdateService, "integration", type: :model do
  shared_let(:type) { create(:type_task) }
  shared_let(:milestone_type) { create(:type_milestone) }
  shared_let(:autosubject_type) do
    create(:type, name: "Autosubject",
                  patterns: { subject: { blueprint: "\#{{id}} by {{author}} - {{status}}", enabled: true } })
  end
  shared_let(:project_types) { [type, milestone_type, autosubject_type] }
  shared_let(:project) do
    create(:project, types: project_types)
  end
  shared_let(:default_status) { create(:default_status, name: "default_status") }
  shared_let(:non_default_status) { create(:status, name: "non_default_status") }

  shared_let(:role) do
    create(:project_role,
           permissions: %i[
             view_work_packages
             edit_work_packages
             add_work_packages
             move_work_packages
             manage_subtasks
             assign_versions
           ])
  end
  shared_let(:user) do
    create(:user, member_with_roles: { project => role })
  end
  shared_let(:status) { default_status }
  shared_let(:priority) { create(:priority) }

  before_all do
    set_factory_default(:priority, priority)
    set_factory_default(:project_with_types, project)
    set_factory_default(:status, status)
    set_factory_default(:user, user)
  end
  before { set_factory_default(:type, type) }

  let(:work_package) do
    create(:work_package,
           subject: "work_package")
  end
  let(:parent_work_package) do
    create(:work_package,
           subject: "parent",
           schedule_manually: false).tap do |w|
      w.children << work_package
      work_package.reload
    end
  end
  let(:grandparent_work_package) do
    create(:work_package,
           subject: "grandparent",
           schedule_manually: false).tap do |w|
      w.children << parent_work_package
    end
  end
  let(:sibling1_attributes) { {} }
  let(:sibling2_attributes) { {} }
  let(:sibling1_work_package) do
    create(:work_package,
           subject: "sibling1",
           parent: parent_work_package,
           **sibling1_attributes)
  end
  let(:sibling2_work_package) do
    create(:work_package,
           subject: "sibling2",
           parent: parent_work_package,
           **sibling2_attributes)
  end
  let(:child_attributes) { {} }
  let(:child_work_package) do
    parent = work_package
    parent.update_column(:schedule_manually, false)
    create(:work_package,
           subject: "child",
           parent:,
           **child_attributes)
  end
  let(:instance) do
    described_class.new(user:,
                        model: work_package)
  end

  subject do
    instance.call(**attributes.merge(send_notifications: false).symbolize_keys)
  end

  describe "updating subject" do
    let(:attributes) { { subject: "New subject" } }

    it "updates the subject" do
      expect(subject)
        .to be_success

      expect(work_package.subject)
        .to eql(attributes[:subject])
    end
  end

  context "when updating the project" do
    shared_let(:target_project) do
      create(:project,
             types: project_types,
             parent: nil)
    end
    let(:target_permissions) { [:move_work_packages] }

    let(:attributes) { { project_id: target_project.id } }

    before do
      create(:member,
             user:,
             project: target_project,
             roles: [create(:project_role, permissions: target_permissions)])
    end

    it "is success and updates the project" do
      expect(subject).to be_success
      expect(work_package.reload.project).to eql target_project
    end

    context "with missing :move_work_packages permission" do
      let(:target_permissions) { [] }

      it "is failure" do
        expect(subject).to be_failure
      end
    end

    describe "time_entries" do
      let!(:time_entries) do
        create_list(:time_entry, 2, project:, entity: work_package)
      end

      it "moves the time entries along" do
        expect(subject)
          .to be_success

        expect(TimeEntry.where(id: time_entries.map(&:id)).pluck(:project_id).uniq)
          .to contain_exactly(target_project.id)
      end
    end

    describe "time entry costs" do
      shared_let(:logging_user) { create(:user) }

      let!(:source_rate) do
        create(:hourly_rate, principal: logging_user, project:, rate: 10.0, valid_from: 2.years.ago)
      end
      let!(:target_rate) do
        create(:hourly_rate, principal: logging_user, project: target_project, rate: 99.0, valid_from: 2.years.ago)
      end
      let!(:time_entry) do
        create(:time_entry,
               project:,
               entity: work_package,
               user: logging_user,
               logged_by: logging_user,
               hours: 2.0)
      end

      it "recalculates the costs using the target project's rate", :aggregate_failures do
        expect(time_entry.reload.costs).to eq(20.0)

        expect(subject)
          .to be_success

        time_entry.reload

        expect(time_entry.project_id).to eq(target_project.id)
        expect(time_entry.rate).to eq(target_rate)
        expect(time_entry.costs).to eq(198.0)
      end

      it "journals the move on the time entry",
         :aggregate_failures,
         with_settings: { journal_aggregation_time_minutes: 0 } do
        expect { subject }
          .to change { time_entry.journals.reload.count }
          .by(1)

        journal = time_entry.journals.last.data

        expect(journal.project_id).to eq(target_project.id)
        expect(journal.rate_id).to eq(target_rate.id)
        expect(journal.costs).to eq(198.0)
      end

      context "when the target project's rate changed after the time was logged" do
        let!(:historic_source_rate) do
          create(:hourly_rate, principal: logging_user, project:, rate: 5.0, valid_from: 4.years.ago)
        end
        let!(:historic_target_rate) do
          create(:hourly_rate, principal: logging_user, project: target_project, rate: 50.0, valid_from: 4.years.ago)
        end
        let!(:time_entry) do
          create(:time_entry,
                 project:,
                 entity: work_package,
                 user: logging_user,
                 logged_by: logging_user,
                 hours: 2.0,
                 spent_on: 3.years.ago.to_date)
        end

        it "re-rates using the rate valid on spent_on, not the current one", :aggregate_failures do
          expect(time_entry.reload.costs).to eq(10.0)

          expect(subject)
            .to be_success

          time_entry.reload

          expect(time_entry.rate).to eq(historic_target_rate)
          expect(time_entry.costs).to eq(100.0)
        end
      end
    end

    describe "memberships" do
      let(:wp_role) { create(:work_package_role, permissions: [:view_work_packages]) }
      let(:other_user) { create(:user) }
      let!(:membership) do
        create(:member, project:, entity: work_package, principal: other_user, roles: [wp_role])
      end

      it "moves memberships for the entity to the new project" do
        expect do
          subject
          membership.reload
        end.to change(membership, :project).from(project).to(target_project)
      end

      describe "when the work package has descendents" do
        let!(:child_membership) do
          create(:member, project:, entity: child_work_package, principal: other_user, roles: [wp_role])
        end

        it "moves memberships for the entity and its descendents to the new project" do
          expect do
            subject
            membership.reload
            child_membership.reload
          end.to change(membership, :project).from(project).to(target_project).and \
            change(child_membership, :project).from(project).to(target_project)
        end
      end
    end

    describe "when a descendant lives in a project the user may not move it from" do
      let(:other_project) { create(:project, types: project_types) }
      let(:other_project_permissions) { [] }
      let!(:unauthorized_descendant) do
        create(:work_package, project: other_project, parent: work_package, subject: "unauthorized descendant")
      end

      before do
        create(:member,
               user:,
               project: other_project,
               roles: [create(:project_role, permissions: other_project_permissions)])
      end

      it "moves the work package but leaves the descendant behind" do
        expect(subject).to be_success

        expect(work_package.reload.project).to eq(target_project)
        expect(unauthorized_descendant.reload.project).to eq(other_project)
        expect(unauthorized_descendant.parent_id).to eq(work_package.id)
      end

      context "with view and move_work_packages permission on the descendant's project" do
        let(:other_project_permissions) { %i[view_work_packages move_work_packages] }

        it "moves the descendant along with the work package" do
          expect(subject).to be_success

          expect(unauthorized_descendant.reload.project).to eq(target_project)
        end
      end

      context "when the descendant's project is invisible to the user" do
        before do
          Member.where(principal: user, project: other_project).destroy_all
        end

        it "moves the work package but leaves the invisible descendant behind" do
          expect(subject).to be_success

          expect(unauthorized_descendant.reload.project).to eq(other_project)
        end
      end

      describe "its time entries and memberships" do
        let(:wp_role) { create(:work_package_role, permissions: [:view_work_packages]) }
        let(:other_user) { create(:user) }
        let!(:descendant_time_entry) do
          create(:time_entry, project: other_project, entity: unauthorized_descendant)
        end
        let!(:descendant_membership) do
          create(:member, project: other_project, entity: unauthorized_descendant, principal: other_user, roles: [wp_role])
        end

        it "does not move them to the target project" do
          expect(subject).to be_success

          expect(descendant_time_entry.reload.project_id).to eq(other_project.id)
          expect(descendant_membership.reload.project_id).to eq(other_project.id)
        end
      end
    end

    describe "when move_descendants: false is passed explicitly" do
      let!(:child_work_package) { super() }
      let(:attributes) { { project_id: target_project.id, move_descendants: false } }

      it "moves only the work package itself, even though the child is movable" do
        expect(subject).to be_success

        expect(work_package.reload.project).to eq(target_project)
        expect(child_work_package.reload.project).to eq(project)
        expect(child_work_package.parent_id).to eq(work_package.id)
      end
    end

    describe "when cross-project work package relations are disabled",
             with_settings: { cross_project_work_package_relations: false } do
      let!(:child_work_package) { super() }

      it "still moves the work package and its (same-project) child by default" do
        expect(subject).to be_success

        expect(work_package.reload.project).to eq(target_project)
        expect(child_work_package.reload.project).to eq(target_project)
      end

      context "when move_descendants: false is passed explicitly" do
        let(:attributes) { { project_id: target_project.id, move_descendants: false } }

        it "fails instead of leaving the child behind in a different project than its parent" do
          expect(subject).to be_failure
          expect(subject.errors.symbols_for(:project_id)).to include(:descendants_would_cross_projects)

          expect(work_package.reload.project).to eq(project)
          expect(child_work_package.reload.project).to eq(project)
        end
      end
    end

    describe "categories" do
      let(:category) { create(:category, project:, name: "Backend") }
      let(:other_category) { create(:category, project:, name: "Frontend") }

      context "with a single category" do
        before do
          work_package.category_ids_replacements = [category.id]
          work_package.save!
        end

        context "with an equally named category in the target project" do
          let!(:target_category) { create(:category, project: target_project, name: category.name) }

          it "replaces the current category by the equally named one" do
            expect(subject).to be_success

            expect(subject.result.category).to eq target_category
            expect(subject.result.reload.categories).to contain_exactly(target_category)
          end
        end

        context "without an equally named category in the target project" do
          before do
            create(:category, project: target_project, name: "Unrelated")
          end

          it "removes the category" do
            expect(subject).to be_success

            expect(subject.result.category).to be_nil
            expect(subject.result.reload.categories).to be_empty
          end
        end

        context "when the categories are cleared in the same update" do
          let!(:target_category) { create(:category, project: target_project, name: category.name) }
          let(:target_permissions) { %i[move_work_packages edit_work_packages] }
          let(:attributes) { { project_id: target_project.id, category_ids: [] } }

          it "removes the category" do
            expect(subject).to be_success

            expect(subject.result.category).to be_nil
            expect(subject.result.reload.categories).to be_empty
          end
        end
      end

      context "with multiple categories",
              with_flag: { work_package_multiple_categories: true },
              with_settings: { work_package_multiple_categories: true } do
        before do
          work_package.category_ids_replacements = [category.id, other_category.id]
          work_package.save!
        end

        context "with equally named categories for all of them in the target project" do
          let!(:target_category) { create(:category, project: target_project, name: category.name) }
          let!(:target_other_category) { create(:category, project: target_project, name: other_category.name) }

          it "replaces all categories by the equally named ones" do
            expect(subject).to be_success

            expect(subject.result.reload.categories).to contain_exactly(target_category, target_other_category)
            expect(subject.result.category).to eq target_category
          end
        end

        context "with an equally named category for only some of them in the target project" do
          let!(:target_other_category) { create(:category, project: target_project, name: other_category.name) }

          it "keeps only the equally named ones" do
            expect(subject).to be_success

            expect(subject.result.reload.categories).to contain_exactly(target_other_category)
            expect(subject.result.category).to eq target_other_category
          end
        end

        context "without equally named categories in the target project" do
          it "removes all categories" do
            expect(subject).to be_success

            expect(subject.result.reload.categories).to be_empty
            expect(subject.result.category).to be_nil
          end
        end

        context "when the categories are set in the same update" do
          let!(:target_category) { create(:category, project: target_project, name: "Target") }
          let(:target_permissions) { %i[move_work_packages edit_work_packages] }
          let(:attributes) { { project_id: target_project.id, category_ids: [target_category.id] } }

          it "applies the given categories" do
            expect(subject).to be_success

            expect(subject.result.reload.categories).to contain_exactly(target_category)
          end
        end
      end

      context "with multiple categories assigned while the feature was active" do
        let!(:target_category) { create(:category, project: target_project, name: category.name) }
        let!(:target_other_category) { create(:category, project: target_project, name: other_category.name) }

        before do
          work_package.category_ids_replacements = [category.id, other_category.id]
          work_package.save!
        end

        it "only carries over the visible category" do
          expect(subject).to be_success

          expect(subject.result.reload.categories).to contain_exactly(target_category)
          expect(subject.result.category).to eq target_category
        end
      end
    end

    describe "version" do
      let(:sharing) { "none" }
      let(:version) do
        create(:version,
               status: "open",
               project:,
               sharing:)
      end

      before do
        work_package.target_versions = [version]
      end

      context "with an unshared version" do
        it "removes the version" do
          expect(subject)
            .to be_success

          expect(subject.result.target_versions.reload)
            .to be_empty
        end

        it "still requires assign_versions for a later version change on the same instance" do
          expect(subject).to be_success

          second_call = described_class
                          .new(user:, model: work_package)
                          .call(target_version_ids: [version.id], send_notifications: false)

          expect(second_call).to be_failure
          expect(second_call.errors.symbols_for(:target_versions)).to include(:error_readonly)
        end
      end

      context "with a system wide shared version" do
        let(:sharing) { "system" }

        it "keeps the version" do
          expect(subject)
            .to be_success

          expect(subject.result.target_versions.reload)
            .to contain_exactly(version)
        end
      end

      context "with an unshared observed in version" do
        before do
          work_package.target_versions = []
          WorkPackageVersion.create!(work_package:, version:, kind: "observed_in")
        end

        it "removes the observed in version" do
          expect(subject)
            .to be_success

          expect(subject.result.observed_in_versions.reload)
            .to be_empty
        end
      end

      context "when moving the work package in project hierarchy" do
        before do
          target_project.update(parent: project)
        end

        context "with an unshared version" do
          it "removes the version" do
            expect(subject)
              .to be_success

            expect(subject.result.target_versions.reload)
              .to be_empty
          end
        end

        context "with a hierarchy shared version" do
          let(:sharing) { "tree" }

          it "keeps the version" do
            expect(subject)
              .to be_success

            expect(subject.result.target_versions.reload)
              .to contain_exactly(version)
          end
        end
      end
    end

    describe "type" do
      shared_let(:other_type) { create(:type) }
      shared_let(:default_type) { type }
      shared_let(:workflow_type) do
        create(:workflow, type: default_type, role:, old_status_id: status.id)
      end
      shared_let(:workflow_other_type) do
        create(:workflow, type: other_type, role:, old_status_id: status.id)
      end

      before do
        project.project_types.create!(type: other_type)

        target_project.project_types.destroy_all
      end

      context "with the type existing in the target project" do
        before do
          target_project.project_types.create!(type:)
        end

        it "keeps the type" do
          expect(subject)
            .to be_success

          expect(subject.result.type)
            .to eql type
        end
      end

      context "with a default type existing in the target project" do
        before do
          target_project.project_types.create!(type: default_type)
        end

        it "uses the default type" do
          expect(subject)
            .to be_success

          expect(subject.result.type)
            .to eql default_type
        end
      end

      context "with only non default types" do
        before do
          target_project.project_types.create!(type: other_type)
        end

        it "is unsuccessful" do
          expect(subject)
            .to be_failure
        end
      end

      context "with an invalid type being provided" do
        before do
          target_project.project_types.create!(type:)
        end

        let(:attributes) do
          { project: target_project,
            type: other_type }
        end

        it "is unsuccessful" do
          expect(subject)
            .to be_failure
        end
      end
    end

    describe "relations" do
      let!(:relation) do
        create(:follows_relation,
               from: work_package,
               to: create(:work_package,
                          project:))
      end

      context "with cross project relations allowed", with_settings: { cross_project_work_package_relations: true } do
        it "keeps the relation" do
          expect(subject)
            .to be_success

          expect(Relation.find_by(id: relation.id))
            .to eql(relation)
        end
      end

      context "with cross project relations disabled", with_settings: { cross_project_work_package_relations: false } do
        it "deletes the relation" do
          expect(subject)
            .to be_success

          expect(Relation.find_by(id: relation.id))
            .to be_nil
        end
      end
    end
  end

  describe "changing the type when the project resolves it to a variant" do
    shared_let(:family_root) { create(:type, name: "Family root") }
    shared_let(:variant) { create(:type_variant, type: family_root, variant_name: "Variant") }
    shared_let(:root_only_status) { create(:status, name: "root_only_status") }

    let(:work_package) { create(:work_package, subject: "work_package", status: root_only_status) }
    let(:attributes) { { type: family_root } }

    before do
      variant.update!(workflow: create(:named_workflow))

      create(:workflow, type: family_root, role:,
                        old_status_id: root_only_status.id, new_status_id: root_only_status.id)
      create(:workflow, type: variant, role:,
                        old_status_id: non_default_status.id, new_status_id: non_default_status.id)

      project.project_types.create!(type: family_root, variant:)
    end

    # root_only_status is valid for the root's workflow but not the variant's, so following the
    # stored root would leave it in place while following the variant has to reassign it.
    it "judges the status against the variant's workflow, not the stored root's" do
      expect(subject).to be_success
      expect(work_package.reload.type).to eq(family_root)
      expect(work_package.status).to eq(default_status)
    end

    context "with a default status on the variant's workflow" do
      before { variant.workflow.update!(default_status: non_default_status) }

      it "reassigns the status to it" do
        expect(subject).to be_success
        expect(work_package.reload.status).to eq(non_default_status)
      end
    end
  end

  describe "changing the type and the status together" do
    shared_let(:other_type) { create(:type, name: "Other type") }
    shared_let(:closed_status) { create(:closed_status) }
    shared_let(:other_role) { create(:project_role) }

    before do
      project.project_types.create!(type: other_type)

      create(:workflow, type:, role:, old_status: default_status, new_status: non_default_status)
      create(:workflow, type: other_type, role: other_role, old_status: default_status, new_status: closed_status)
    end

    context "when requesting a status the user's workflow does not allow" do
      let(:attributes) { { type: other_type, status: closed_status } }

      it "is rejected and leaves the work package unchanged" do
        expect(subject).to be_failure
        expect(subject.errors.symbols_for(:status)).to include(:changed_together_with_type)
        expect(work_package.reload).to have_attributes(type:, status: default_status)
      end
    end

    context "when changing only the type" do
      let(:attributes) { { type: other_type } }

      it "keeps the status without a cause on the journal" do
        expect(subject).to be_success
        expect(work_package.reload).to have_attributes(type: other_type, status: default_status)
        expect(work_package.journals.last.cause).to be_empty
      end
    end

    context "when changing only the type to one the status is not valid for" do
      let(:work_package) { create(:work_package, subject: "work_package", status: non_default_status) }
      let(:attributes) { { type: other_type } }

      it "updates the status and records the type change as the cause on the journal" do
        expect(subject).to be_success
        expect(work_package.reload).to have_attributes(type: other_type, status: default_status)
        expect(work_package.journals.last.cause)
          .to eq("type" => "type_changed", "old_type_id" => type.id, "new_type_id" => other_type.id)
      end

      context "with a cause given by the caller" do
        let(:attributes) { { type: other_type, journal_cause: Journal::CausedByWorkPackageParentDeletion.new } }

        it "keeps that cause" do
          expect(subject).to be_success
          expect(work_package.reload.journals.last.cause).to eq("type" => "work_package_parent_deleted")
        end
      end

      context "with the status changed afterwards in a separate update within the aggregation time" do
        let(:status_update) do
          described_class
            .new(user:, model: work_package.reload)
            .call(status: closed_status, send_notifications: false)
        end

        before do
          create(:workflow, type: other_type, role:, old_status: default_status, new_status: closed_status)
        end

        it "keeps the type change and its cause in a journal of its own" do
          expect(subject).to be_success
          expect(status_update).to be_success

          type_change_journal, status_change_journal = work_package.reload.journals.last(2)

          expect(type_change_journal.cause)
            .to eq("type" => "type_changed", "old_type_id" => type.id, "new_type_id" => other_type.id)
          expect(type_change_journal.details)
            .to include("type_id" => [type.id, other_type.id],
                        "status_id" => [non_default_status.id, default_status.id])

          expect(status_change_journal.cause).to be_empty
          expect(status_change_journal.details)
            .to include("status_id" => [default_status.id, closed_status.id])
          expect(status_change_journal.details).not_to include("type_id")
        end
      end
    end
  end

  describe "changing the status in a project whose variant's workflow lacks it" do
    shared_let(:target_project) { create(:project, types: project_types) }
    shared_let(:target_variant) { create(:type_variant, type:, project: target_project, variant_name: "Target") }
    shared_let(:target_default) { create(:status, name: "target_default") }

    before do
      target_variant.update!(workflow: create(:named_workflow, default_status: target_default))
      create(:status_transition, type_variant: target_variant, role:, old_status: target_default, new_status: default_status)
      target_project.project_types.find_by(type:).update!(variant: target_variant)
      create(:member, user:, project: target_project, roles: [role])
    end

    context "when the work package is already there" do
      let(:work_package) { create(:work_package, project: target_project, status: non_default_status) }
      let(:attributes) { { status_id: target_default.id } }

      it "lets it move to the workflow's default status" do
        expect(subject).to be_success
        expect(work_package.reload.status).to eq(target_default)
      end
    end

    context "when moving it there along with the status" do
      let(:work_package) { create(:work_package, status: non_default_status) }
      let(:attributes) { { project_id: target_project.id, status_id: target_default.id } }

      it "lets it move to the workflow's default status" do
        expect(subject).to be_success
        expect(work_package.reload.status).to eq(target_default)
      end
    end

    context "when its status is part of that workflow without a way to the default" do
      let(:work_package) { create(:work_package, project: target_project, status: default_status) }
      let(:attributes) { { status_id: target_default.id } }

      it "keeps the workflow's rule" do
        expect(subject).to be_failure
        expect(subject.errors.symbols_for(:status)).to include(:status_transition_invalid)
      end
    end
  end

  describe "inheriting dates" do
    let(:attributes) do
      {
        start_date: Time.zone.today - 8.days,
        due_date: Time.zone.today + 12.days
      }
    end
    let(:sibling1_attributes) do
      {
        start_date: Time.zone.today - 5.days,
        due_date: Time.zone.today + 10.days
      }
    end
    let(:sibling2_attributes) do
      {
        due_date: Time.zone.today + 16.days
      }
    end

    before do
      parent_work_package
      grandparent_work_package
      sibling1_work_package
      sibling2_work_package
    end

    it "works and inherits" do
      expect(subject)
        .to be_success

      # receives the provided start/finish date
      expect(work_package)
        .to have_attributes(start_date: attributes[:start_date],
                            due_date: attributes[:due_date])

      # receives the min/max of the children's start/finish date
      [parent_work_package,
       grandparent_work_package].each do |wp|
        wp.reload
        expect(wp)
          .to have_attributes(start_date: attributes[:start_date],
                              due_date: sibling2_work_package.due_date)
      end

      # sibling dates are unchanged
      sibling1_work_package.reload
      expect(sibling1_work_package)
        .to have_attributes(start_date: sibling1_attributes[:start_date],
                            due_date: sibling1_attributes[:due_date])

      sibling2_work_package.reload
      expect(sibling2_work_package)
        .to have_attributes(start_date: sibling2_attributes[:start_date],
                            due_date: sibling2_attributes[:due_date])

      expect(subject.all_results)
        .to contain_exactly(work_package, parent_work_package, grandparent_work_package)
    end
  end

  describe "inheriting done_ratio" do
    let(:attributes) do
      {
        estimated_hours: 10.0,
        remaining_hours: 5.0
      }
    end
    let(:sibling1_attributes) do
      # no estimated or remaining hours
      {}
    end
    let(:sibling2_attributes) do
      {
        estimated_hours: 100.0,
        remaining_hours: 25.0,
        parent: parent_work_package
      }
    end

    before do
      parent_work_package
      grandparent_work_package
      sibling1_work_package
      sibling2_work_package
    end

    it "works and inherits average done ratio of leaves weighted by work values" do
      expect(subject)
        .to be_success

      # sets it to the computation between estimated_hours and remaining_hours
      expect(work_package.done_ratio)
        .to eq(50)

      [parent_work_package,
       grandparent_work_package].each do |wp|
        wp.reload

        # sibling1 not factored in as its estimated and remaining hours are nil
        #
        # Total factored in estimated_hours (work_package + sibling2) = 110
        # Total factored in remaining_hours (work_package + sibling2) = 30
        # Work done = 80
        # Calculated done ratio rounded up = (80 / 110) * 100
        expect(wp.derived_done_ratio)
          .to eq(73)
      end

      # unchanged
      sibling1_work_package.reload
      expect(sibling1_work_package.done_ratio)
        .to be_nil

      sibling2_work_package.reload
      expect(sibling2_work_package.done_ratio)
        .to eq(75) # Was not changed as

      # Returns changed work packages
      expect(subject.all_results)
        .to contain_exactly(work_package, parent_work_package, grandparent_work_package)
    end
  end

  describe "inheriting estimated_hours" do
    let(:attributes) { { estimated_hours: 7 } }
    let(:sibling1_attributes) do
      # no estimated hours
      {}
    end
    let(:sibling2_attributes) do
      {
        estimated_hours: 5
      }
    end
    let(:child_attributes) do
      {
        estimated_hours: 10
      }
    end

    before do
      parent_work_package
      grandparent_work_package
      sibling1_work_package
      sibling2_work_package
      child_work_package
    end

    it "works and inherits" do
      expect(subject)
        .to be_success

      # receives the provided value
      expect(work_package.estimated_hours)
        .to eql(attributes[:estimated_hours].to_f)

      # receive the sum of the children's estimated hours
      [parent_work_package,
       grandparent_work_package].each do |wp|
        sum = sibling1_attributes[:estimated_hours].to_f +
              sibling2_attributes[:estimated_hours].to_f +
              attributes[:estimated_hours].to_f +
              child_attributes[:estimated_hours].to_f

        wp.reload

        expect(wp.estimated_hours).to be_nil
        expect(wp.derived_estimated_hours).to eql(sum)
      end

      # sibling hours are unchanged
      sibling1_work_package.reload
      expect(sibling1_work_package.estimated_hours)
        .to be_nil

      sibling2_work_package.reload
      expect(sibling2_work_package.estimated_hours)
        .to eql(sibling2_attributes[:estimated_hours].to_f)

      # child hours are unchanged
      child_work_package.reload
      expect(child_work_package.estimated_hours)
        .to eql(child_attributes[:estimated_hours].to_f)

      # Returns changed work packages
      expect(subject.all_results)
        .to contain_exactly(work_package, parent_work_package, grandparent_work_package)
    end
  end

  describe "inheriting ignore_non_working_days" do
    let(:attributes) { { ignore_non_working_days: true } }

    before do
      parent_work_package
      grandparent_work_package
      sibling1_work_package
    end

    it "propagates the value up the ancestor chain" do
      expect(subject)
        .to be_success

      # receives the provided value
      expect(work_package.reload.ignore_non_working_days)
        .to be_truthy

      # parent and grandparent receive the value
      expect(parent_work_package.reload.ignore_non_working_days)
        .to be_truthy
      expect(grandparent_work_package.reload.ignore_non_working_days)
        .to be_truthy

      # Returns changed work packages
      expect(subject.all_results)
        .to contain_exactly(work_package, parent_work_package, grandparent_work_package)
    end
  end

  describe "closing duplicates on closing status" do
    let(:status_closed) do
      create(:status,
             category: "closed") do |status_closed|
        create(:workflow,
               old_status: status,
               new_status: status_closed,
               type:,
               role:)
      end
    end
    let!(:duplicate_work_package) do
      create(:work_package, subject: "duplicate") do |wp|
        create(:relation, relation_type: Relation::TYPE_DUPLICATES, from: wp, to: work_package)
      end
    end

    let(:attributes) { { status: status_closed } }

    it "works and closes duplicates" do
      expect(subject)
        .to be_success

      duplicate_work_package.reload

      expect(work_package.status)
        .to eql(attributes[:status])
      expect(duplicate_work_package.status)
        .to eql(attributes[:status])
    end
  end

  describe "rescheduling work packages along follows/hierarchy relations" do
    # layout
    #                   following_parent_work_package +-follows- following2_parent_work_package   following3_parent_work_package
    #                                    |                                 |                          /                  |
    #                                hierarchy                          hierarchy                 hierarchy            hierarchy
    #                                    |                                 |                        /                    |
    #                                    +                                 +                       +                     |
    # work_package +-follows- following_work_package     following2_work_package +-follows- following3_work_package      +
    #                                                                                            following3_sibling_work_package
    let_work_packages(<<~TABLE)
      hierarchy                         | MTWTFSS                               | scheduling mode | predecessors
      work_package                      | XXXXXX                                | manual          |
      following_parent_work_package     |       XXXXXXXXXXXXXXX                 | automatic       |
        following_work_package          |       XXXXXXXXXXXXXXX                 | automatic       | work_package
      following2_parent_work_package    |                      XXXXX            | automatic       | following_parent_work_package
        following2_work_package         |                      XXXXX            | automatic       |
      following3_parent_work_package    |                           XXXXXXXXXXX | automatic       |
        following3_work_package         |                           XXXXX       | automatic       | following2_work_package
        following3_sibling_work_package |                                 XXXXX | manual          |
    TABLE
    let(:attributes) do
      {
        start_date: work_package.start_date + 5.days,
        due_date: work_package.due_date + 5.days
      }
    end

    let(:monday) { Date.current.next_occurring(:monday) }

    it "propagates the changes to start/finish date along" do
      expect(subject)
        .to be_success

      # Returns changed work packages
      expect(subject.all_results)
        .to contain_exactly(work_package,
                            following_parent_work_package, following_work_package,
                            following2_parent_work_package, following2_work_package,
                            following3_parent_work_package, following3_work_package)

      expect_work_packages(subject.all_results + [following3_sibling_work_package], <<~TABLE)
        subject                           | MTWTFSS                               |
        work_package                      |      XXXXXX                           |
        following_parent_work_package     |            XXXXXXXXXXXXXXX            |
          following_work_package          |            XXXXXXXXXXXXXXX            |
        following2_parent_work_package    |                           XXXXX       |
          following2_work_package         |                           XXXXX       |
        following3_parent_work_package    |                                XXXXXX |
          following3_work_package         |                                XXXXX  |
          following3_sibling_work_package |                                 XXXXX |
      TABLE
    end
  end

  describe "setting duration of a work_package with a predecessor to zero (Regression #63598)" do
    let_work_packages(<<~TABLE)
      hierarchy    | MTWTFSS | scheduling mode | predecessors
      predecessor  | XX      | manual          |
      work_package |   X     | automatic       | predecessor
    TABLE
    let(:attributes) do
      {
        duration: 0
      }
    end

    it "rejects the change" do
      expect(subject)
        .to be_failure

      expect(subject.errors.attribute_names).to contain_exactly(:duration)
      expect(subject.errors.details).to include(duration: [{ count: 0, error: :greater_than, value: 0 }])
    end
  end

  describe "rescheduling work packages with a parent having a follows relation (Regression #43220)" do
    let(:predecessor_attributes) do
      {
        start_date: Time.zone.today + 1.day,
        due_date: Time.zone.today + 3.days
      }
    end

    let!(:predecessor_work_package) do
      create(:work_package,
             subject: "predecessor",
             **predecessor_attributes) do |wp|
        create(:follows_relation, from: parent_work_package, to: wp)
      end
    end

    let(:parent_work_package) do
      create(:work_package, subject: "parent", schedule_manually: false)
    end

    let(:expected_parent_dates) do
      {
        start_date: Time.zone.today + 4.days,
        due_date: Time.zone.today + 4.days
      }
    end

    let(:expected_child_dates) do
      {
        start_date: Time.zone.today + 4.days,
        due_date: nil
      }
    end

    # `schedule_manually: true` is the default value. Adding it here anyway for explicitness.
    let(:attributes) { { parent: parent_work_package, schedule_manually: true } }

    it "sets the parent and child dates correctly" do
      expect(subject)
        .to be_success

      expect(parent_work_package.reload.slice(:start_date, :due_date).symbolize_keys)
        .to eq(expected_parent_dates)

      expect(work_package.reload.slice(:start_date, :due_date).symbolize_keys)
        .to eq(expected_child_dates)

      expect(subject.all_results.uniq)
        .to contain_exactly(work_package, parent_work_package)
    end
  end

  describe "changing the parent" do
    let_work_packages(<<~TABLE)
      hierarchy                     | MTWTFSS    | scheduling mode
      former_parent_work_package    | XXXXXXX    | automatic
        work_package                |     XXX    | manual
        former_sibling_work_package | XXXX       | manual
      new_parent_work_package       |        XXX | automatic
        new_sibling_work_package    |        XXX | manual
    TABLE

    let(:attributes) { { parent: new_parent_work_package } }

    it "changes the parent reference and reschedules former and new parent" do
      expect(subject)
        .to be_success

      expect(subject.all_results.uniq)
        .to contain_exactly(work_package, former_parent_work_package, new_parent_work_package)

      expect(work_package.reload.parent).to eq(new_parent_work_package)

      expect_work_packages(subject.all_results + [former_sibling_work_package, new_sibling_work_package], <<~TABLE)
        subject                       | MTWTFSS     |
        # updates the former parent's dates based on the only remaining child (former sibling)
        former_parent_work_package    | XXXX        |
          former_sibling_work_package | XXXX        |
        # updates the new parent's dates based on the moved work package and its now sibling
        new_parent_work_package       |     XXXXXX  |
          work_package                |     XXX     |
          new_sibling_work_package    |        XXX  |
      TABLE
    end
  end

  context "when being manually scheduled and setting the parent" do
    let(:attributes) { { parent: new_parent } }

    before do
      set_non_working_week_days("saturday", "sunday")
    end

    context "without dates and with the parent being restricted in its ability to be moved" do
      let_work_packages(<<~TABLE)
        subject                | MTWTFSS | scheduling mode | predecessors
        work_package           |         | manual          |
        new_parent_predecessor |   X     | manual          |
        new_parent             |         | automatic       | follows new_parent_predecessor with lag 3
      TABLE

      it "schedules parent to start and end at soonest working start date and the child to start at the parent start" do
        expect_work_packages(subject.all_results, <<~TABLE)
          subject      | MTWTFSS   |
          new_parent   |         X |
          work_package |         [ |
        TABLE
      end
    end

    context "without dates, with a duration and with the parent being restricted in its ability to be moved" do
      let_work_packages(<<~TABLE)
        subject                | MTWTFSS | duration | scheduling mode | predecessors
        work_package           |         |        4 | manual          |
        new_parent_predecessor |   X     |          | manual          |
        new_parent             |         |          | automatic       | follows new_parent_predecessor with lag 3
      TABLE

      it "schedules the moved work package to start at the parent soonest date and sets due date to keep the same duration " \
         "and schedules the parent dates to match the child dates" do
        expect_work_packages(subject.all_results, <<~TABLE)
          subject      | MTWTFSS      |
          new_parent   |         XXXX |
          work_package |         XXXX |
        TABLE
      end
    end

    context "with the parent being restricted in its ability to be moved and with a due date before parent constraint" do
      let_work_packages(<<~TABLE)
        subject                | MTWTFSS   | scheduling mode | predecessors
        work_package           | ]         | manual          |
        new_parent_predecessor | X         | manual          |
        new_parent             |           | automatic       | follows new_parent_predecessor with lag 3
      TABLE

      it "schedules the moved work package to start and end at the parent soonest working start date" do
        expect_work_packages(subject.all_results, <<~TABLE)
          subject      | MTWTFSS |
          new_parent   |     X   |
          work_package |     X   |
        TABLE
      end
    end

    context "with the parent being restricted in its ability to be moved and with a due date after parent constraint" do
      let_work_packages(<<~TABLE)
        subject                | MTWTFSS   | scheduling mode | predecessors
        work_package           |         ] | manual          |
        new_parent_predecessor | X         | manual          |
        new_parent             |           | automatic       | follows new_parent_predecessor with lag 3
      TABLE

      it "schedules the moved work package to start at the parent soonest working start date and keep the due date" do
        expect_work_packages(subject.all_results, <<~TABLE)
          subject      | MTWTFSS   |
          new_parent   |     X..XX |
          work_package |     X..XX |
        TABLE
      end
    end

    context "with the parent being restricted but work package already has both dates set" do
      let_work_packages(<<~TABLE)
        subject                | MTWTFSS   | scheduling mode | predecessors
        work_package           |        XX | manual          |
        new_parent_predecessor | X         | manual          |
        new_parent             |           | automatic       | follows new_parent_predecessor with lag 3
      TABLE

      it "does not reschedule the moved work package, and sets new parent dates to child dates" do
        expect_work_packages(subject.all_results, <<~TABLE)
          subject      | MTWTFSS   | scheduling mode
          new_parent   |        XX | automatic
          work_package |        XX | manual
        TABLE
      end
    end
  end

  describe "setting an automatically scheduled parent having a predecessor restricting it moving to an earlier date" do
    context "when the work package is automatically scheduled with both dates set " \
            "and start date is before predecessor's due date" do
      let_work_packages(<<~TABLE)
        subject                | MTWTFSS        | scheduling mode | predecessors
        new_parent_predecessor | XX             | manual          |
        new_parent             |         XXXXXX | automatic       | new_parent_predecessor
        work_package           |  XXX           | automatic       |
      TABLE
      let(:attributes) { { parent: new_parent } }

      it "reschedules the work package and the parent to start ASAP while being limited by the predecessor" do
        expect(subject).to be_success
        expect(work_package.reload.parent).to eq new_parent
        expect(subject.all_results.map(&:subject)).to contain_exactly("work_package", "new_parent")

        # The work_package dates are moved to the parent's soonest start date.
        # The parent dates are the same as its child.
        expect_work_packages(subject.all_results + [new_parent_predecessor], <<~TABLE)
          subject                | MTWTFSS | scheduling mode
          new_parent_predecessor | XX      | manual
          new_parent             |   XXX   | automatic
          work_package           |   XXX   | automatic
        TABLE
      end
    end

    context "when the work package is automatically scheduled with both dates set after predecessor's due date" do
      let_work_packages(<<~TABLE)
        subject                | MTWTFSS        | scheduling mode | predecessors
        new_parent_predecessor | XX             | manual          |
        new_parent             |         XXXXXX | automatic       | new_parent_predecessor
        work_package           |     XXX        | automatic       |
      TABLE
      let(:attributes) { { parent: new_parent } }

      it "reschedules the work package to start ASAP and keeps the duration; " \
         "the parent is rescheduled like its child" do
        expect(subject).to be_success
        expect(work_package.reload.parent).to eq new_parent
        expect(subject.all_results.map(&:subject)).to contain_exactly("work_package", "new_parent")

        # The work_package dates are moved to the parent's soonest start date.
        # The parent dates are the same as its child.
        expect_work_packages(subject.all_results + [new_parent_predecessor], <<~TABLE)
          subject                | MTWTFSS | scheduling mode
          new_parent_predecessor | XX      | manual
          new_parent             |   XXX   | automatic
          work_package           |   XXX   | automatic
        TABLE
      end
    end

    context "when the work package is automatically scheduled without any dates set" do
      let_work_packages(<<~TABLE)
        subject                | MTWTFSS        | scheduling mode | predecessors
        new_parent_predecessor | XX             | manual          |
        new_parent             |         XXXXXX | automatic       | new_parent_predecessor
        work_package           |                | automatic       |
      TABLE
      let(:attributes) { { parent: new_parent } }

      it "reschedules the work package to start ASAP and leaves its due date unset; " \
         "the parent is rescheduled to start ASAP too and end on the same day (use child start date as due date)" do
        expect(subject).to be_success
        expect(work_package.reload.parent).to eq new_parent
        expect(subject.all_results.map(&:subject)).to contain_exactly("work_package", "new_parent")

        # The work_package start date is set to the parent's soonest start date.
        # Both parent dates are the same as its child start date.
        expect_work_packages(subject.all_results + [new_parent_predecessor], <<~TABLE)
          subject                | MTWTFSS | scheduling mode
          new_parent_predecessor | XX      | manual
          new_parent             |   X     | automatic
          work_package           |   [     | automatic
        TABLE
      end
    end

    context "when the work package is automatically scheduled with only a due date being set before predecessor's due date" do
      let_work_packages(<<~TABLE)
        subject                | MTWTFSS        | scheduling mode | predecessors
        new_parent_predecessor | XX             | manual          |
        new_parent             |         XXXXXX | automatic       | new_parent_predecessor
        work_package           | ]              | automatic       |
      TABLE
      let(:attributes) { { parent: new_parent } }

      it "reschedules the work package to start ASAP and changes the due date to be the same as start date; " \
         "the parent is rescheduled like its child" do
        expect(subject).to be_success
        expect(work_package.reload.parent).to eq new_parent
        expect(subject.all_results.map(&:subject)).to contain_exactly("work_package", "new_parent")

        # The work_package start date is set to the parent's soonest start date.
        # The work_package due date is moved to the same as start date (can't start earlier).
        # The parent dates are the same as its child.
        expect_work_packages(subject.all_results + [new_parent_predecessor], <<~TABLE)
          subject                | MTWTFSS | scheduling mode
          new_parent_predecessor | XX      | manual
          new_parent             |   X     | automatic
          work_package           |   X     | automatic
        TABLE
      end
    end

    context "when the work package is automatically scheduled with only a due date being set after predecessor's due date" do
      let_work_packages(<<~TABLE)
        subject                | MTWTFSS        | scheduling mode | predecessors
        new_parent_predecessor | XX             | manual          |
        new_parent             |         XXXXXX | automatic       | new_parent_predecessor
        work_package           |       ]        | automatic       |
      TABLE
      let(:attributes) { { parent: new_parent } }

      it "reschedules the work package to start ASAP and keeps the due date; " \
         "the parent is rescheduled like its child" do
        expect(subject).to be_success
        expect(work_package.reload.parent).to eq new_parent
        expect(subject.all_results.map(&:subject)).to contain_exactly("work_package", "new_parent")

        # The work_package start date is set to the parent's soonest start date.
        # The work_package due date is kept.
        # The parent dates are the same as its child.
        expect_work_packages(subject.all_results + [new_parent_predecessor], <<~TABLE)
          subject                | MTWTFSS | scheduling mode
          new_parent_predecessor | XX      | manual
          new_parent             |   XXXXX | automatic
          work_package           |   XXXXX | automatic
        TABLE
      end
    end

    context "when the work package is manually scheduled with dates set" do
      let_work_packages(<<~TABLE)
        subject                | MTWTFSS        | scheduling mode | predecessors
        new_parent_predecessor | XX             | manual          |
        new_parent             |         XXXXXX | automatic       | new_parent_predecessor
        work_package           |  XXX           | manual          |
      TABLE
      let(:attributes) { { parent: new_parent } }

      it "sets parent's dates to be the same as the work package despite the predecessor constraints" do
        expect(subject).to be_success
        expect(work_package.reload.parent).to eq new_parent
        expect(subject.all_results.map(&:subject)).to contain_exactly("work_package", "new_parent")

        # The work_package dates are not changed as it's manually scheduled.
        # The parent dates are the same as its child. The follows relation is
        # ignored as children dates always take precedence over relations.
        expect_work_packages(subject.all_results + [new_parent_predecessor], <<~TABLE)
          subject                | MTWTFSS | scheduling mode
          new_parent_predecessor | XX      | manual
          new_parent             |  XXX    | automatic
          work_package           |  XXX    | manual
        TABLE
      end
    end

    context "when the work package has its own predecessor which ends later than its future " \
            "parent predecessor (Bug #63296)" do
      let_work_packages(<<~TABLE)
        subject                | MTWTFSSmtwtf   | scheduling mode | predecessors
        new_parent_predecessor | XXX            | manual          |
        new_parent             |    XX          | automatic       | new_parent_predecessor
        predecessor            |        XXX     | manual          |
        work_package           |           XX   | automatic       | predecessor
      TABLE
      let(:attributes) { { parent: new_parent } }

      it "sets its dates according to its own soonest start and its new parent soonest start" \
         "then it sets parent's dates to be the same as the work package" do
        expect(subject).to be_success
        expect(work_package.reload.parent).to eq new_parent
        expect(subject.all_results.map(&:subject)).to contain_exactly("work_package", "new_parent")

        expect_work_packages(subject.all_results + [new_parent_predecessor, predecessor], <<~TABLE)
          subject                | MTWTFSSmtwtf   |
          new_parent_predecessor | XXX            |
          new_parent             |           XX   |
          predecessor            |        XXX     |
          work_package           |           XX   |
        TABLE
      end
    end

    context "when the work package changes its parent" do
      let_work_packages(<<~TABLE)
        subject                | MTWTFSSmtwtf   | scheduling mode | predecessors
        new_parent_predecessor | XXX            | manual          |
        new_parent             |    XX          | automatic       | new_parent_predecessor
        old_parent_predecessor |        XXX     | manual          |
        old_parent             |           XX   | automatic       | old_parent_predecessor
          work_package         |           XX   | automatic       |
      TABLE
      let(:attributes) { { parent: new_parent } }

      it "sets its dates according to its own soonest start and its new parent " \
         "soonest start, not its old parent" do
        expect(subject).to be_success
        expect(work_package.reload.parent).to eq new_parent
        expect(subject.all_results.map(&:subject)).to contain_exactly("work_package")

        expect_work_packages(WorkPackage.all, <<~TABLE)
          subject                | MTWTFSSmtwtf   | scheduling mode
          new_parent_predecessor | XXX            | manual
          new_parent             |    XX          | automatic
            work_package         |    XX          | automatic
          old_parent_predecessor |        XXX     | manual
          old_parent             |           XX   | automatic
        TABLE
      end
    end

    context "when the work package and the parent being set have different ignore_working_days values" do
      before do
        set_non_working_week_days("saturday", "sunday")
      end

      let_work_packages(<<~TABLE)
        hierarchy          | MTWTFSSmt | scheduling mode | days counting     | predecessors
        parent_predecessor |   XXX     | manual          | working days only |
        parent             |        XX | automatic       | working days only | parent_predecessor
          wp all days      |        XX | automatic       | working days only |
        # predecessor is here so that work_package can be in automatic scheduling mode
        predecessor        | XX        | manual          | working days only |
        work_package       |   XX      | automatic       | all days          | predecessor
      TABLE
      let(:attributes) { { parent: } }

      it "calculates correctly the soonest working day for the child using the child's ignore_working_days value" do
        # actually it does not calculate dates correctly in SetAttributesService,
        # but the rescheduling happening later in the UpdateService moves it
        # correctly and updates the parent accordingly
        expect(subject).to be_success
        expect(work_package.reload.parent).to eq parent

        # TODO: "parent" is there twice because it is updated once in the
        # SetScheduleService which sets the parent dates to the children's
        # dates, and once in the UpdateAncestorsService which sets the
        # ignore_non_working_days value. This problem is registered in bug
        # #61758.
        expect(subject.all_results.map(&:subject)).to contain_exactly("work_package", "parent", "parent")

        expect_work_packages(WorkPackage.all, <<~TABLE)
          subject            | MTWTFSSmt | scheduling mode | days counting
          parent_predecessor |   XXX     | manual          | working days only
          parent             |      XXXX | automatic       | all days
            wp all days      |        XX | automatic       | working days only
          predecessor        | XX        | manual          | working days only
          work_package       |      XX   | automatic       | all days
        TABLE
      end
    end

    context "when the work package is automatically scheduled, has a child and no dates" do
      let_work_packages(<<~TABLE)
        hierarchy              | MTWTFSS        | scheduling mode | predecessors
        new_parent_predecessor | XX             | manual          |
        new_parent             |   XXXXXX       | automatic       | new_parent_predecessor
        work_package           |                | automatic       |
          child                |                | automatic       |
      TABLE
      let(:attributes) { { parent: new_parent } }

      it "sets child start date to be soonest start, " \
         "and parent and work package start and due dates to be child start date" do
        expect(subject).to be_success
        expect(work_package.reload.parent).to eq new_parent
        expect(subject.all_results.map(&:subject)).to contain_exactly("child", "work_package", "new_parent")

        expect_work_packages(subject.all_results + [new_parent_predecessor], <<~TABLE)
          subject                | MTWTFSS | scheduling mode
          new_parent_predecessor | XX      | manual
          new_parent             |   X     | automatic
          work_package           |   X     | automatic
          child                  |   [     | automatic
        TABLE
      end
    end

    context "with work packages having automatically generated subjects, " \
            "when the work package is automatically scheduled, has a child and no dates" do
      before { set_factory_default(:type, autosubject_type) }

      let_work_packages(<<~TABLE)
        hierarchy              | MTWTFSS        | scheduling mode | predecessors
        new_parent_predecessor | XXXX           | manual          |
        new_parent             |     XXXX       | automatic       | new_parent_predecessor
        work_package           |                | automatic       |
          child                |                | automatic       | child_predecessor
        child_predecessor      |                | manual          |
      TABLE
      let(:attributes) { { parent: new_parent } }

      it "sets child start date to be soonest start (after new grandparent predecessor), " \
         "and grandparent and work package start and due dates to be same as child start date" do
        expect(subject).to be_success
        expect(work_package.reload.parent).to eq new_parent
        expect(subject.all_results.map(&:id)).to contain_exactly(child.id, work_package.id, new_parent.id)

        expect_work_packages(subject.all_results + [new_parent_predecessor], <<~TABLE)
          identifier             | MTWTFSS | scheduling mode
          new_parent_predecessor | XXXX      | manual
          new_parent             |     X     | automatic
          work_package           |     X     | automatic
          child                  |     [     | automatic
        TABLE
      end
    end
  end

  context "when updating child dates" do
    context "with a hierarchy of ancestors" do
      let_work_packages(<<~TABLE)
        | hierarchy          | MTWTFSS | scheduling mode
        | grandparent        | XXX     | automatic
        |   parent           | XXX     | automatic
        |     child          | XXX     | automatic
        |       work_package | XXX     | manual
      TABLE

      let(:attributes) { { start_date: _table.tuesday, due_date: _table.friday } }

      it "updates the dates of the whole ancestors hierarchy" do
        expect(subject).to be_success
        expect(subject.all_results.pluck(:subject)).to contain_exactly("work_package", "child", "parent", "grandparent")

        expect_work_packages_after_reload([work_package, child, parent, grandparent], <<~TABLE)
          | subject            | MTWTFSS | scheduling mode
          | grandparent        |  XXXX   | automatic
          |   parent           |  XXXX   | automatic
          |     child          |  XXXX   | automatic
          |       work_package |  XXXX   | manual
        TABLE
      end
    end

    context "with work packages having automatically generated subjects" do
      before { set_factory_default(:type, autosubject_type) }

      let_work_packages(<<~TABLE)
        | hierarchy      | MTWTFSS | scheduling mode
        | parent         | XXX     | automatic
        |   child        | XX      | manual
        |   work_package |   X     | manual
      TABLE

      let(:attributes) { { start_date: _table.thursday, due_date: _table.friday } }

      it "updates the dates of the parent" do
        expect(subject).to be_success
        expect(subject.all_results.pluck(:id)).to contain_exactly(work_package.id, parent.id)

        expect_work_packages_after_reload([parent, child, work_package], <<~TABLE)
          | identifier     | MTWTFSS | scheduling mode
          | parent         | XXXXX   | automatic
          |   child        | XX      | manual
          |   work_package |    XX   | manual
        TABLE
      end
    end
  end

  context "when switching scheduling mode to automatic" do
    let(:attributes) { { schedule_manually: false } }

    before do
      set_non_working_week_days("saturday", "sunday")
    end

    context "when the work package has a manually scheduled child " \
            "and a predecessor restricting it moving to an earlier date" do
      let_work_packages(<<~TABLE)
        | hierarchy    | MTWTFSS | scheduling mode | predecessors
        | predecessor  |   XX    | manual          |
        | work_package | XXX     | manual          | predecessor
        |   child      |  X      | manual          |
      TABLE

      it "sets the dates to the child dates, despite the predecessor" do
        expect(subject).to be_success
        expect(subject.all_results.pluck(:subject)).to contain_exactly("work_package")

        expect_work_packages_after_reload([work_package, predecessor, child], <<~TABLE)
          | subject      | MTWTFSS | scheduling mode
          | predecessor  |   XX    | manual
          | work_package |  X      | automatic
          | child        |  X      | manual
        TABLE
      end
    end

    context "when the work package has an automatically scheduled child " \
            "and a predecessor restricting it moving to an earlier date" do
      let_work_packages(<<~TABLE)
        | hierarchy         | MTWTFSS | scheduling mode | predecessors
        | predecessor       |   XX    | manual          |
        | child_predecessor | X       | manual          |
        | work_package      |  XXXX   | manual          | predecessor
        |   child           |  XXX    | automatic       | child_predecessor
      TABLE

      it "sets the dates to start after the predecessor" do
        expect(subject).to be_success
        expect(subject.all_results.pluck(:subject)).to contain_exactly("work_package", "child")

        expect_work_packages_after_reload([predecessor, child_predecessor, work_package, child], <<~TABLE)
          | subject           | MTWTFSS   | scheduling mode
          | predecessor       |   XX      | manual
          | child_predecessor | X         | manual
          | work_package      |     X..XX | automatic
          | child             |     X..XX | automatic
        TABLE
      end
    end

    context "when the work package has an automatically scheduled child, " \
            "a second manually scheduled child and a predecessor restricting it moving to an earlier date" do
      let_work_packages(<<~TABLE)
        | hierarchy    | MTWTFSS | scheduling mode | predecessors
        | predecessor  |   XX    | manual          |
        | work_package |  XXXX   | manual          | predecessor
        |   child1     | X       | manual          |
        |   child2     |  XX     | automatic       | child1
      TABLE

      it "reschedule the automatic child to start after the predecessor and parent dates span over both children dates" do
        expect(subject).to be_success
        expect(subject.all_results.pluck(:subject)).to contain_exactly("work_package", "child2")

        expect_work_packages_after_reload([predecessor, work_package, child1, child2], <<~TABLE)
          | subject           | MTWTFSS  | scheduling mode
          | predecessor       |   XX     | manual
          | work_package      | XXXXX..X | automatic
          | child1            | X        | manual
          | child2            |     X..X | automatic
        TABLE
      end
    end

    context "when the work package has two children with dates" do
      let_work_packages(<<~TABLE)
        | hierarchy    | MTWTFSS | scheduling mode
        | work_package | XXX     | manual
        |   child1     |  X      | manual
        |   child2     |         | manual
        |   child3     |    XX   | manual
      TABLE

      it "sets the parent start and due dates to the children earliest and latest dates" do
        expect(subject).to be_success
        expect(subject.all_results.pluck(:subject)).to contain_exactly("work_package")

        expect_work_packages_after_reload([work_package, child1, child2, child3], <<~TABLE)
          | subject      | MTWTFSS | scheduling mode
          | work_package |  XXXX   | automatic
          | child1       |  X      | manual
          | child2       |         | manual
          | child3       |    XX   | manual
        TABLE
      end
    end

    context "when the work package has two children with start dates only (no due dates)" do
      let_work_packages(<<~TABLE)
        | hierarchy    | MTWTFSS | scheduling mode
        | work_package | XXX     | manual
        |   child1     |  [      | manual
        |   child2     |    [    | manual
      TABLE

      it "sets the parent start and due dates to the children earliest and latest start dates" do
        expect(subject).to be_success
        expect(subject.all_results.pluck(:subject)).to contain_exactly("work_package")

        expect_work_packages_after_reload([work_package, child1, child2], <<~TABLE)
          | subject      | MTWTFSS | scheduling mode
          | work_package |  XXX    | automatic
          | child1       |  [      | manual
          | child2       |    [    | manual
        TABLE
      end
    end

    context "when the work package has two children with due dates only (no start dates)" do
      let_work_packages(<<~TABLE)
        | hierarchy    | MTWTFSS | scheduling mode
        | work_package | XXX     | manual
        |   child1     |  ]      | manual
        |   child2     |     ]   | manual
      TABLE

      it "sets the parent start and due dates to the children earliest and latest due dates" do
        expect(subject).to be_success
        expect(subject.all_results.pluck(:subject)).to contain_exactly("work_package")

        expect_work_packages_after_reload([work_package, child1, child2], <<~TABLE)
          | subject      | MTWTFSS | scheduling mode
          | work_package |  XXXX   | automatic
          | child1       |  ]      | manual
          | child2       |     ]   | manual
        TABLE
      end
    end

    context "when the work package has one child without dates" do
      let_work_packages(<<~TABLE)
        | hierarchy    | MTWTFSS | scheduling mode
        | work_package | XXX     | manual
        |   child      |         | manual
      TABLE

      it "clears the parent dates" do
        expect(subject).to be_success
        expect(subject.all_results.pluck(:subject)).to contain_exactly("work_package")

        expect_work_packages_after_reload([work_package, child], <<~TABLE)
          | subject      | MTWTFSS | scheduling mode
          | work_package |         | automatic
          | child        |         | manual
        TABLE
      end
    end

    context "when the work package has working days only and the child has not" do
      let_work_packages(<<~TABLE)
        | hierarchy    | scheduling mode | days counting
        | work_package | manual          | working days only
        |   child      | manual          | all days
      TABLE

      it "unsets working days only for the parent" do
        expect(subject).to be_success
        expect(subject.all_results.pluck(:subject)).to contain_exactly("work_package")

        expect_work_packages_after_reload([work_package, child], <<~TABLE)
          | hierarchy    | scheduling mode | days counting
          | work_package | automatic       | all days
          |   child      | manual          | all days
        TABLE
      end
    end

    context "when the work package has not working days only and the child has" do
      let_work_packages(<<~TABLE)
        | hierarchy    | scheduling mode | days counting
        | work_package | manual          | all days
        |   child      | manual          | working days only
      TABLE

      it "sets working days only for the parent" do
        expect(subject).to be_success
        expect(subject.all_results.pluck(:subject)).to contain_exactly("work_package")

        expect_work_packages_after_reload([work_package, child], <<~TABLE)
          | hierarchy    | scheduling mode | days counting
          | work_package | automatic       | working days only
          |   child      | manual          | working days only
        TABLE
      end
    end

    context "when the work package has working days only and one of the children has not" do
      let_work_packages(<<~TABLE)
        | hierarchy    | scheduling mode | days counting
        | work_package | manual          | working days only
        |   child1     | manual          | working days only
        |   child2     | manual          | all days
      TABLE

      it "unsets working days only for the parent" do
        expect(subject).to be_success
        expect(subject.all_results.pluck(:subject)).to contain_exactly("work_package")

        expect_work_packages_after_reload([work_package, child1, child2], <<~TABLE)
          | hierarchy    | scheduling mode | days counting
          | work_package | automatic       | all days
          |   child1     | manual          | working days only
          |   child2     | manual          | all days
        TABLE
      end
    end
  end

  context "when setting dates" do
    before do
      set_non_working_week_days("saturday", "sunday")
    end

    context "on a manually scheduled parent having a predecessor" do
      let_work_packages(<<~TABLE)
        | hierarchy    | MTWTFSS | scheduling mode | predecessors
        | predecessor  |   XX    | manual          |
        | work_package | XXX     | manual          | predecessor
        |   child      |  X      | manual          |
      TABLE

      # change due date of work package from Wednesday to Friday
      let(:attributes) { { due_date: work_package.due_date + 2.days } }

      it "sets the dates to the given dates" do
        expect(subject).to be_success

        expect_work_packages_after_reload([work_package, predecessor, child], <<~TABLE)
          | subject      | MTWTFSS | scheduling mode
          | predecessor  |   XX    | manual
          | work_package | XXXXX   | manual
          | child        |  X      | manual
        TABLE
      end
    end
  end

  describe "due_date and ignore_non_working_days combinations" do
    before do
      set_non_working_week_days("saturday", "sunday")
    end

    context "on an automatically scheduled successor whose start date is after a non-working day" do
      shared_let_work_packages(<<~TABLE)
        | subject      | MTWTFSSmtwtfss | scheduling mode | days counting     | successors
        | predecessor  |   XX           | manual          | working days only | work_package with lag 1
        | work_package |        XXX     | automatic       | working days only |
      TABLE

      context "when setting ignore_non_working_days to true" do
        let(:attributes) { { ignore_non_working_days: true } }

        it "moves the start date earlier to start on a non-working day " \
           "and keeps the current due date and updates the duration accordingly" do
          expect(subject).to be_success

          expect_work_packages_after_reload([work_package, predecessor], <<~TABLE)
            | subject      | MTWTFSSmtwtfss | scheduling mode | days counting
            | predecessor  |   XX           | manual          | working days only
            | work_package |      XXXXX     | automatic       | all days
          TABLE
        end
      end

      context "when setting ignore_non_working_days to true and setting a due date" do
        let(:attributes) { { ignore_non_working_days: true, due_date: _table.next_friday } }

        it "moves the start date earlier to start on a non-working day and uses the given due date" do
          expect(subject).to be_success

          expect_work_packages_after_reload([work_package, predecessor], <<~TABLE)
            | subject      | MTWTFSSmtwtfss | scheduling mode | days counting
            | predecessor  |   XX           | manual          | working days only
            | work_package |      XXXXXXX   | automatic       | all days
          TABLE
        end
      end

      context "when setting ignore_non_working_days to true and unsetting the due date" do
        let(:attributes) { { ignore_non_working_days: true, due_date: nil } }

        it "moves the start date earlier to start on a non-working day and removes the due date and duration" do
          expect(subject).to be_success

          expect_work_packages_after_reload([work_package, predecessor], <<~TABLE)
            | subject      | MTWTFSSmtwtfss | duration | scheduling mode | days counting
            | predecessor  |   XX           |        2 | manual          | working days only
            | work_package |      [         |          | automatic       | all days
          TABLE
        end
      end
    end

    context "on an automatically scheduled successor whose start and due dates are on non-working days " \
            "when setting only ignore_non_working_days to false" do
      let_work_packages(<<~TABLE)
        | subject      | MTWTFSSmtwtfss | duration | scheduling mode | days counting     | successors
        | predecessor  |   XX           |        2 | manual          | working days only | work_package with lag 1
        | work_package |      XXXXXXXX  |        8 | automatic       | all days          |
      TABLE

      let(:attributes) { { ignore_non_working_days: false } }

      it "moves the dates to the next working day and adjusts the duration accordingly" do
        expect(subject).to be_success

        expect_work_packages_after_reload([work_package, predecessor], <<~TABLE)
          | subject      | MTWTFSSmtwtfss  | duration | scheduling mode | days counting
          | predecessor  |   XX            |        2 | manual          | working days only
          | work_package |        XXXXX..X |        6 | automatic       | working days only
        TABLE
      end
    end

    context "on an automatically scheduled work package with a wrong automatically scheduled start date " \
            "even without setting any attributes" do
      # There was a bug in previous versions where the lag was all-days when
      # successor's ignore_non_working_days was true, leading to a start being
      # too early. The correct behavior for lag is to be working days only, even
      # if the successor ignores non-working days.
      #
      # The update service must be able to fix these wrong dates.
      let_work_packages(<<~TABLE)
        | subject      | MTWTFSSmtwt | scheduling mode | days counting     | successors
        | predecessor  |   XX        | manual          | working days only | work_package with lag 3
        | work_package |        XX   | automatic       | all days          |
      TABLE
      let(:attributes) { {} }

      it "moves the start date to the correct date " \
         "and moves the due date too to keep same duration" do
        expect(subject).to be_success

        expect_work_packages_after_reload([work_package, predecessor], <<~TABLE)
          | subject      | MTWTFSSmtwt | scheduling mode | days counting
          | predecessor  |   XX        | manual          | working days only
          | work_package |          XX | automatic       | all days
        TABLE
      end
    end
  end

  context "when changing the type of a work package with children into a milestone" do
    let_work_packages(<<~TABLE)
      | hierarchy    | MTWTFSS | scheduling mode
      | work_package | XXX     | automatic
      |   child      | XXX     | manual
    TABLE
    let(:attributes) { { type: milestone_type } }

    it "returns only one error: work package has children and cannot be changed into a milestone (Bug #62190)" do
      expect(subject).to be_failure
      expect(subject.errors.attribute_names).to contain_exactly(:type)
      expect(subject.errors.details).to include(type: [{ error: :cannot_be_milestone_due_to_children }])
    end
  end

  describe "removing the parent on a work package which precedes its sibling" do
    let_work_packages(<<~TABLE)
      hierarchy              | MTWTFSS     | scheduling mode | predecessors
      parent_work_package    | XXXXXXXXXXX | automatic       |
        work_package         | XXXX        | manual          |
        sibling_work_package |     XXXXXXX | automatic       | work_package
    TABLE

    let(:attributes) { { parent: nil } }

    it "removes the parent and reschedules it" do
      expect(subject)
        .to be_success
      expect(subject.all_results.uniq)
        .to contain_exactly(work_package, parent_work_package)
      expect(work_package.reload.parent).to be_nil

      expect_work_packages(subject.all_results + [sibling_work_package], <<~TABLE)
        subject                | MTWTFSS     | scheduling mode
        # work package itself is unchanged (except for the parent)
        work_package           | XXXX        | manual
        # parent is rescheduled to the sibling's dates
        parent_work_package    |     XXXXXXX | automatic
          sibling_work_package |     XXXXXXX | automatic
      TABLE
    end
  end

  context "when removing the last child of an automatically scheduled parent" do
    let(:attributes) { { parent: nil } }

    describe "when the parent has predecessors and successors" do
      let_work_packages(<<~TABLE)
        hierarchy      | MTWTFSS | scheduling mode | predecessors
        predecessor    | X       | manual          |
        parent         |    XXX  | automatic       | predecessor
          work_package |    XXX  | manual          |
        successor      |       X | automatic       | parent
      TABLE

      it "keeps former parent duration and moves it to its soonest start date, and successors are rescheduled" do
        expect(subject)
          .to be_success
        expect(subject.all_results.pluck(:subject))
          .to contain_exactly("work_package", "parent", "successor")
        expect(work_package.reload.parent).to be_nil

        expect_work_packages(subject.all_results + [predecessor], <<~TABLE)
          subject        | MTWTFSS | scheduling mode |
          predecessor    | X       | manual          |
          parent         |  XXX    | automatic       |
          successor      |     X   | automatic       |

          work_package   |    XXX  | manual          |
        TABLE
      end
    end

    describe "when the parent has no predecessors" do
      let_work_packages(<<~TABLE)
        hierarchy      | MTWTFSS | scheduling mode
        # the child will be removed
        parent         |    XXX  | automatic
          work_package |    XXX  | manual
      TABLE

      it "keeps former parent dates and switch to manual scheduling mode" do
        expect(subject).to be_success
        expect(subject.all_results.pluck(:subject))
          .to contain_exactly("work_package", "parent")
        expect(work_package.reload.parent).to be_nil

        expect_work_packages(subject.all_results, <<~TABLE)
          subject        | MTWTFSS | scheduling mode
          parent         |    XXX  | manual
          work_package   |    XXX  | manual
        TABLE
      end
    end
  end

  context "with work packages having automatically generated subjects" do
    shared_let(:work_package, reload: true) { create(:work_package, type: autosubject_type) }
    let(:attributes) { { description: "new description" } }

    it "updates the subject along with the requested updates" do
      expect(subject).to be_success
      expect(subject.result).to eq(work_package)

      expect(work_package.reload).to have_attributes(
        description: "new description",
        subject: "##{work_package.id} by #{user.name} - #{default_status.name}"
      )
    end

    context "when no attribute is changed" do
      let(:attributes) { {} }

      before do
        work_package.subject = autosubject_type.default_variant.enabled_patterns[:subject].resolve(work_package)
        work_package.save!
      end

      it "does not lead to a new journal entry" do
        expect { subject }
          .not_to change { work_package.journals.count }
      end
    end
  end

  describe "creating labels typed into the work package" do
    let(:attributes) { { label_names: %w[charlie Alpha bravo] } }
    let(:saved_work_package) { work_package.reload }
    let(:service_result) { subject }

    before { work_package }

    def stub_first_label_lookup_miss
      calls = 0
      allow(Label).to receive(:named).and_wrap_original do |original, *args|
        (calls += 1) == 1 ? Label.none : original.call(*args)
      end
    end

    it "creates the labels in case-insensitive name order" do
      expect(service_result).to be_success

      created = Label.where(name: %w[bravo Alpha charlie]).order(:id).pluck(:name)
      expect(created).to eq(%w[Alpha bravo charlie])
    end

    it "reuses a label another save created after validation" do
      other = create(:label, name: "bravo")
      stub_first_label_lookup_miss

      expect(service_result).to be_success
      expect(Label.where("LOWER(name) = 'bravo'").count).to eq(1)
      expect(saved_work_package.labels).to include(other)
    end

    it "rolls the created labels back when the work package cannot be saved" do
      allow_any_instance_of(WorkPackage).to receive(:save).and_return(false) # rubocop:disable RSpec/AnyInstance

      expect { service_result }.not_to change(Label, :count)
      expect(service_result).to be_failure
    end

    context "when a label cannot be created" do
      let(:failure) do
        ServiceResult.failure(result: nil).tap { it.errors.add(:name, :blank) }
      end

      before do
        service = instance_double(Labels::FindOrCreateService, call: failure)
        allow(Labels::FindOrCreateService).to receive(:new).and_return(service)
      end

      it "fails with a labels error and leaves the labels alone" do
        expect(service_result).to be_failure
        expect(service_result.errors.symbols_for(:labels)).to contain_exactly(:blank)
        expect(work_package.reload.labels).to be_empty
      end
    end
  end

  context "with an automatically generated subject containing labels" do
    shared_let(:labels_type) do
      create(:type, name: "Labeled autosubject",
                    patterns: { subject: { blueprint: "\#{{id}} [{{labels}}]", enabled: true } }).tap do |type|
        project.project_types.create!(type:)
      end
    end
    shared_let(:frontend_label) { create(:label, name: "Frontend") }
    shared_let(:bug_label) { create(:label, name: "Bug") }
    shared_let(:work_package, reload: true) { create(:work_package, type: labels_type, project:) }

    context "when only the labels are updated" do
      let(:attributes) { { label_ids: [frontend_label.id, bug_label.id] } }

      it "regenerates the subject with the new labels" do
        expect(subject).to be_success

        expect(work_package.reload.subject).to eq("##{work_package.id} [Frontend, Bug]")
      end
    end

    context "when the labels are removed" do
      let(:attributes) { { label_ids: [] } }

      before do
        create(:labeling, labelable: work_package, label: frontend_label)
      end

      it "regenerates the subject without the labels" do
        expect(subject).to be_success

        expect(work_package.reload.subject).to eq("##{work_package.id} [[Labels]]")
      end
    end
  end

  context "with a variant inheriting its subject configuration from its base" do
    shared_let(:variant) do
      create(:type_variant, type: autosubject_type, variant_name: "Inheriting").tap do |v|
        link_configuration(v, aspect: TypeVariant::DEFAULTS)
      end
    end

    shared_let(:work_package, reload: true) { create(:work_package, type: autosubject_type, project:) }

    let(:attributes) { { description: "new description" } }

    before { project.project_types.find_by(type: autosubject_type).update!(variant:) }

    it "generates the subject from the inherited pattern" do
      expect(subject).to be_success

      expect(work_package.reload).to have_attributes(
        description: "new description",
        subject: "##{work_package.id} by #{user.name} - #{default_status.name}"
      )
    end
  end

  describe "replacing the attachments" do
    let!(:old_attachment) do
      create(:attachment, container: work_package)
    end
    let!(:other_users_attachment) do
      create(:attachment, container: nil, author: create(:user))
    end
    let!(:new_attachment) do
      create(:attachment, container: nil, author: user)
    end

    # rubocop:disable RSpec/ExampleLength
    it "reports on invalid attachments and replaces the existent with the new if everything is valid" do
      work_package.attachments.reload

      result = instance.call(attachment_ids: [other_users_attachment.id])

      expect(result)
        .to be_failure

      expect(result.errors.symbols_for(:attachments))
        .to contain_exactly(:does_not_exist)

      expect(work_package.attachments.reload)
        .to contain_exactly(old_attachment)

      expect(other_users_attachment.reload.container)
        .to be_nil

      result = instance.call(attachment_ids: [new_attachment.id])

      expect(result)
        .to be_success

      expect(work_package.attachments.reload)
        .to contain_exactly(new_attachment)

      expect(new_attachment.reload.container)
        .to eql work_package

      expect(Attachment.find_by(id: old_attachment.id))
        .to be_nil

      result = instance.call(attachment_ids: [])

      expect(result)
        .to be_success

      expect(work_package.attachments.reload)
        .to be_empty

      expect(Attachment.all)
        .to contain_exactly(other_users_attachment)
    end
    # rubocop:enable RSpec/ExampleLength
  end

  ##
  # Regression test for #27746
  # - Parent: A
  # - Child1: B
  # - Child2: C
  #
  # Trying to set parent of C to B failed because parent relation is requested before change is saved.
  describe "Changing parent to a new one that has the same parent as the current element (Regression #27746)" do
    shared_let(:admin) { create(:admin) }
    let(:user) { admin }

    let(:project) { create(:project) }
    let!(:wp_a) { create(:work_package) }
    let!(:wp_b) { create(:work_package, parent: wp_a) }
    let!(:wp_c) { create(:work_package, parent: wp_a) }

    let(:work_package) { wp_c }

    let(:attributes) { { parent: wp_b } }

    it "allows changing the parent" do
      expect(subject).to be_success
    end
  end

  describe "Changing type to one that does not have the current status (Regression #27780)" do
    shared_let(:new_type) { create(:type) }

    let(:attributes) { { type: new_type } }

    before do
      project.project_types.create!(type: new_type)
    end

    context "when the work package does NOT have default status" do
      before do
        work_package.update(status: non_default_status)
      end

      it "assigns the default status" do
        expect(subject).to be_success

        expect(work_package.status).to eq(Status.default)
      end
    end

    context "when the work package does have default status" do
      before do
        create(:workflow, type: new_type, role:, old_status_id: default_status.id)
        work_package.update(status: default_status)
      end

      it "does not change the status" do
        expect(subject).to be_success

        expect(new_type.default_variant.statuses).to include(default_status)

        expect(work_package)
          .not_to be_saved_change_to_status_id
      end
    end
  end

  describe "removing an invalid parent" do
    # The parent does not have a required custom field set but will need to be touched since
    # the dates, inherited from its children (and then the only remaining child), will have to be updated.
    let!(:parent) do
      create(:work_package,
             type: project.enabled_types.first,
             schedule_manually: false,
             start_date: Time.zone.today - 1.day,
             due_date: Time.zone.today + 5.days)
    end
    let!(:custom_field) do
      create(:integer_wp_custom_field, is_required: true, is_for_all: true, default_value: nil) do |cf|
        project.enabled_variants.first.custom_field_ids |= [cf.id]
      end
    end
    let!(:sibling) do
      create(:work_package,
             type: project.enabled_types.first,
             parent:,
             start_date: Time.zone.today + 1.day,
             due_date: Time.zone.today + 5.days,
             custom_field.attribute_name => 5)
    end
    let!(:attributes) { { parent: nil } }

    before do
      # must use `update` as we are using `shared_let`
      work_package.update(
        start_date: Time.zone.today - 1.day,
        due_date: Time.zone.today + 1.day,
        type: project.enabled_types.first,
        parent:,
        custom_field.attribute_name => 8
      )
    end

    it "removes the parent successfully and reschedules the parent" do
      # Unload the `ancestor_hierarchies` association so that we don't validate the associated
      # records. `closure_tree`'s behavior is to reload the associations after save, even if they
      # weren't loaded, see: https://github.com/ClosureTree/closure_tree/blob/
      # 509f6dfa58da18bb4bff6ded0469263216579a90/lib/closure_tree/hierarchy_maintenance.rb#L44-L45
      #
      # However, having the associations loaded will cause an unexpected association validation
      # in rails, when using custom validation contexts.
      # The `associated_records_to_validate_or_save` method from AR will return different objects
      # when a custom context is provided, vs when a default context is present, leading to a
      # different set of associated objects being validated. As a result, calling `wp.valid?` will
      # pass, while calling `wp.valid?(:custom_context)` will fail with an error on the
      # `closure_tree`'s `self_and_ancestors` association.
      # https://github.com/rails/rails/blob/9f39c019243138d73bb265ec32da9aee26b2c18f/
      # activerecord/lib/active_record/autosave_association.rb#L298-L306
      #
      # The inconsistency is on rails' side, but in this testcase it can be avoided by
      # unloading the `self_and_ancestors` relation on the work package.
      # The likelihood of this issue to happen in the application is rather small because,
      # the `self_and_ancestors` association is loaded in an `after_save` hook. In order to happen,
      # we must validate or save a record again after it was already saved in the current request.
      # Once the issue is fixed, it is safe to remove the association reset.
      # https://github.com/rails/rails/issues/54807

      work_package.association(:self_and_ancestors).reset

      # ensure the parent missing custom field is validated
      parent.custom_values_to_validate = parent.custom_field_values

      expect(parent.valid?(:saving_custom_fields)).to be(false)

      expect(subject).to be_success

      expect(work_package.reload.parent).to be_nil

      parent.reload
      expect(parent).not_to be_valid(:saving_custom_fields)
      expect(parent.start_date)
        .to eql(sibling.start_date)
      expect(parent.due_date)
        .to eql(sibling.due_date)
    end
  end

  describe "updating an invalid work package" do
    # The work package does not have a required custom field set.
    let(:mandatory_custom_field) do
      create(:integer_wp_custom_field, is_required: true, is_for_all: true, default_value: nil) do |cf|
        project.enabled_variants.first.custom_field_ids |= [cf.id]
      end
    end
    let(:attributes) { { subject: "A new subject" } }

    before do
      work_package.update(
        subject: "The old subject",
        type: project.enabled_types.first
      )
      # Creating the mandatory custom field after the work package is already saved.
      # That turns the work package invalid as the mandatory custom field is not set.
      mandatory_custom_field
    end

    it "ignores the mandatory custom field because no value is provided" do
      expect(subject).to be_success

      expect(work_package.reload.subject)
        .to eq "A new subject"
    end

    context "when the mandatory custom field is provided but invalid" do
      let(:attributes) { { subject: "A new subject", "custom_field_#{mandatory_custom_field.id}" => "" } }

      it "is a failure and does not save the change" do
        expect(subject).to be_failure

        expect(work_package.reload.subject)
          .to eq "The old subject"
      end
    end
  end

  describe "updating the type (custom field resetting)" do
    let(:new_type) { create(:type) }
    let!(:custom_field_of_current_type) do
      create(:integer_wp_custom_field, default_value: nil) do |cf|
        type.default_variant.custom_field_ids |= [cf.id]
      end
    end
    let!(:custom_field_of_new_type) do
      create(:integer_wp_custom_field, default_value: 8) do |cf|
        new_type.default_variant.custom_field_ids |= [cf.id]
      end
    end
    let(:attributes) do
      { type: new_type }
    end

    before do
      project.project_types.create!(type: new_type)
      work_package.update(
        type: type,
        custom_field_of_current_type.attribute_name => 5
      )
    end

    it "is success, removes the existing custom field value and sets the default for the new one" do
      expect(subject).to be_success

      expect(work_package.reload.custom_values.pluck(:custom_field_id, :value))
        .to eq [[custom_field_of_new_type.id, "8"]]
    end
  end

  context "when a predecessor with a child is made a child of its successor" do
    let_work_packages(<<~TABLE)
      hierarchy    | scheduling mode | successors
      work_package | automatic       | successor
        child      | manual          |
      successor    | automatic       |
    TABLE
    let(:attributes) do
      {
        parent: successor
      }
    end

    # Bug #64973: this was causing an infinite loop when computing the future
    # dates of the predecessor.
    it "displays an error about the inability to have multiple relations between the same work packages (Bug #64973)" do
      expect(subject).to be_failure

      expect(subject.errors.attribute_names).to contain_exactly(:parent)
      # the error message in this case is far from ideal
      expect(subject.errors.details).to include(parent: [{ error: :cant_link_a_work_package_with_a_descendant }])
    end
  end

  context "when a work package with a child and a grandchild is made a child of its child" do
    let_work_packages(<<~TABLE)
      hierarchy      | scheduling mode
      work_package   | automatic
        child        | automatic
          grandchild | manual
    TABLE
    let(:attributes) do
      {
        parent: child
      }
    end

    # Bug #65062: this was causing an infinite loop when computing automatically
    # scheduled ancestors of the updated work package.
    it "displays an error about the inability to have multiple relations between the same work packages (Bug #65062)" do
      expect(subject).to be_failure

      expect(subject.errors.attribute_names).to contain_exactly(:parent)
      # the error message in this case is far from ideal
      expect(subject.errors.details).to include(parent: [{ error: :cant_link_a_work_package_with_a_descendant }])
    end
  end

  describe "versions" do
    let!(:version1) { create(:version, project:) }
    let!(:version2) { create(:version, project:) }
    let!(:version3) { create(:version, project:) }

    context "with multiple target_versions", with_settings: { work_package_multiple_versions: false } do
      subject(:service) { instance.call(target_version_ids: [version1.id, version2.id, version3.id], send_notifications: false) }

      it { expect(service).to be_failure }

      it "fails with appropriate message" do
        expect(service.message).to eq "Target Versions can only hold a single value."
      end
    end

    context "when writing new target versions" do
      subject(:service) { instance.call(target_version_ids: [version1.id], send_notifications: false) }

      it { expect(service).to be_success }

      it "updates the target versions" do
        service
        expect(work_package.reload.target_versions).to contain_exactly(version1)
      end
    end

    context "when replacing existing target versions" do
      subject(:service) { instance.call(target_version_ids: [version2.id], send_notifications: false) }

      before do
        WorkPackageVersion.create!(work_package:, version: version1, kind: "target")
      end

      it { expect(service).to be_success }

      it "updates the target versions" do
        service
        expect(work_package.reload.target_versions).to contain_exactly(version2)
      end
    end

    context "when removing target versions" do
      subject(:service) { instance.call(target_version_ids: [], send_notifications: false) }

      before do
        WorkPackageVersion.create!(work_package:, version: version1, kind: "target")
      end

      it { expect(service).to be_success }

      it "updates the target versions" do
        service
        expect(work_package.reload.target_versions).to be_empty
      end
    end

    context "when updating target versions alongside another attribute",
            with_settings: { journal_aggregation_time_minutes: 0 } do
      subject(:service) do
        instance.call(subject: "Updated subject", target_version_ids: [version1.id], send_notifications: false)
      end

      it "creates a single journal capturing both changes" do
        expect { service }.to change { work_package.journals.count }.by(1)

        details = work_package.journals.reload.last.details
        expect(details["subject"]).to eq(["work_package", "Updated subject"])
        expect(details["target_versions"]).to eq([nil, version1.id.to_s])
      end
    end

    context "when updating only target versions",
            with_settings: { journal_aggregation_time_minutes: 0 } do
      subject(:service) { instance.call(target_version_ids: [version1.id], send_notifications: false) }

      it "creates a single journal capturing the new target versions" do
        expect { service }.to change { work_package.journals.count }.by(1)

        expect(work_package.journals.reload.last.details["target_versions"])
          .to eq([nil, version1.id.to_s])
      end
    end

    context "when writing observed in versions" do
      subject(:service) { instance.call(observed_in_version_ids: [version1.id], send_notifications: false) }

      it { expect(service).to be_success }

      it "does not change target versions" do
        expect { service }.not_to change(work_package, :target_versions)
      end

      it "creates observed_in_versions" do
        service
        expect(work_package.reload.observed_in_versions).to contain_exactly(version1)
      end
    end
  end
end
