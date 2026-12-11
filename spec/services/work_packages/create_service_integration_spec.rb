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

RSpec.describe WorkPackages::CreateService, "integration", type: :model do
  let(:user) do
    create(:user, member_with_roles: { project => role })
  end
  let(:role) do
    create(:project_role,
           permissions: %i[view_work_packages add_work_packages manage_subtasks assign_versions])
  end

  let(:type) do
    create(:type,
           default_status_id: default_status.id,
           custom_fields: [custom_field])
  end
  # Ordered after `type` so the assertion below shows the work package takes the project's
  # first type rather than the one new projects are seeded with.
  let(:default_type) do
    create(:type, position: type.position + 1, default_variant_enabled_in_all_projects: true)
  end
  let(:project) { create(:project, types: [type, default_type]) }
  let(:parent) do
    create(:work_package,
           subject: "parent",
           schedule_manually: false,
           project:,
           type:)
  end
  let(:instance) { described_class.new(user:) }
  let(:custom_field) { create(:work_package_custom_field) }
  let(:other_status) { create(:status) }
  let(:default_status) { create(:default_status) }
  let(:priority) { create(:priority) }
  let(:default_priority) { create(:default_priority) }
  let(:attributes) { {} }
  let(:new_work_package) do
    service_result
      .result
  end
  let(:service_result) do
    instance
      .call(**attributes)
  end

  before do
    other_status
    default_status
    priority
    default_priority
    type
    default_type
    login_as(user)
  end

  context "when the only type of the project is a milestone" do
    let(:default_type) do
      create(:type_milestone)
    end
    let(:project) { create(:project, types: [default_type]) }

    describe "call without date attributes" do
      let(:attributes) do
        { subject: "blubs", project: }
      end

      it "creates the default type without errors" do
        expect(service_result).to be_success
        expect(service_result.errors).to be_empty
      end
    end

    describe "call with a parent non-milestone with dates" do
      let(:parent) do
        create(:work_package,
               project:,
               schedule_manually: false,
               start_date: "2024-01-01",
               due_date: "2024-01-10",
               type: create(:type))
      end
      let(:attributes) do
        { subject: "blubs", project:, parent: }
      end

      it "creates the default type without errors" do
        expect(service_result).to be_success
        expect(service_result.errors).to be_empty
      end
    end
  end

  describe "#call" do
    let(:attributes) do
      { subject: "blubs",
        project:,
        estimated_hours: 10.0,
        remaining_hours: 5.0,
        parent:,
        start_date: Date.current,
        due_date: Date.current + 3.days }
    end

    it "creates the work_package with the provided attributes and sets the user as a watcher" do
      # successful
      expect(service_result)
        .to be_success

      # attributes set as desired
      attributes.each do |key, value|
        expect(new_work_package.send(key))
          .to eql value
      end

      # service user as author
      expect(new_work_package.author)
        .to eql(user)

      # assign the default status
      expect(new_work_package.status)
        .to eql(default_status)

      # assign the first type in the project, not the one activated in new projects
      expect(new_work_package.type)
        .to eql(type)

      # assign the default priority
      expect(new_work_package.priority)
        .to eql(default_priority)

      # parent updated
      parent.reload
      expect(parent.derived_done_ratio)
        .to eq 50
      expect(parent.start_date)
        .to eql attributes[:start_date]
      expect(parent.due_date)
        .to eql attributes[:due_date]

      # adds the user (author) as watcher
      expect(new_work_package.watcher_users)
        .to contain_exactly(user)
    end

    it "creates only one WorkflowJob and one JournalsCompletedJob for the created work package" do
      # avoid setting the parent to avoid creating unrelated jobs
      attributes[:parent] = nil

      # create objects before clearing jobs to make sure unrelated jobs are cleared
      project
      clear_enqueued_jobs
      expect(service_result).to be_success

      got_enqueued_jobs = enqueued_jobs.pluck(:job)
      expect(got_enqueued_jobs)
        .to contain_exactly(WorkPackages::WorkflowJob,
                            Notifications::WorkflowJob,
                            Journals::CompletedJob)
    end

    describe "setting the attachments" do
      let!(:other_users_attachment) do
        create(:attachment, container: nil, author: create(:user))
      end
      let!(:users_attachment) do
        create(:attachment, container: nil, author: user)
      end

      it "reports on invalid attachments and sets the new if everything is valid" do
        result = instance.call(**attributes, attachment_ids: [other_users_attachment.id])

        expect(result)
          .to be_failure

        expect(result.errors.symbols_for(:attachments))
          .to contain_exactly(:does_not_exist)

        # The parent work package
        expect(WorkPackage.count)
          .to be 1

        expect(other_users_attachment.reload.container)
          .to be_nil

        result = instance.call(**attributes, attachment_ids: [users_attachment.id])

        expect(result)
          .to be_success

        expect(result.result.attachments)
          .to contain_exactly(users_attachment)

        expect(users_attachment.reload.container)
          .to eql result.result
      end
    end

    describe "with a child creation with both dates and work" do
      let(:start_date) { Date.current }
      let(:due_date) { start_date + 3.days }
      let(:attributes) do
        {
          subject: "child",
          project:,
          parent:,
          estimated_hours: 5,
          start_date:,
          due_date:
        }
      end

      it "correctly updates the parent values" do
        expect(service_result)
          .to be_success

        parent.reload
        expect(parent.derived_estimated_hours).to eq(5)
        expect(parent.start_date).to eq(start_date)
        expect(parent.due_date).to eq(due_date)
      end
    end

    describe "writing timestamps" do
      shared_let(:user) { create(:admin) }
      shared_let(:other_user) { create(:user) }

      let(:created_at) { 11.days.ago }

      let(:attributes) do
        {
          subject: "child",
          project:,
          author: other_user,
          created_at:
        }
      end

      context "when enabled", with_settings: { apiv3_write_readonly_attributes: true } do
        it "sets created_at accordingly" do
          expect(service_result)
            .to be_success

          expect(new_work_package.created_at).to equal_time_without_usec(created_at)
        end
      end

      context "when enabled, but disallowed field", with_settings: { apiv3_write_readonly_attributes: true } do
        let(:attributes) do
          {
            subject: "child",
            project:,
            author: other_user,
            updated_at: created_at
          }
        end

        it "rejects updated_at" do
          expect(service_result)
            .not_to be_success

          expect(new_work_package.errors.symbols_for(:updated_at))
            .to contain_exactly(:error_readonly)
        end
      end

      context "when disabled", with_settings: { apiv3_write_readonly_attributes: false } do
        it "rejects the creation" do
          expect(service_result)
            .not_to be_success

          expect(new_work_package.errors.symbols_for(:created_at))
            .to contain_exactly(:error_readonly)
        end
      end
    end
  end

  describe "the status a new work package starts in" do
    let(:workflow_default) { create(:status) }

    before { type.default_variant.workflow.update!(default_status: workflow_default) }

    subject(:work_package) { instance.call(subject: "New work package", project:, **attributes).result }

    context "with a type" do
      let(:attributes) { { type: } }

      it "is the default status of its type's workflow" do
        expect(work_package.status).to eq(workflow_default)
      end
    end

    context "without a type" do
      let(:attributes) { {} }

      it "is the default status of the first type's workflow" do
        expect(work_package.type).to eq(type)
        expect(work_package.status).to eq(workflow_default)
      end

      context "when progress is derived from the status", with_settings: { work_package_done_ratio: "status" } do
        let(:workflow_default) { create(:status, default_done_ratio: 30) }

        it "takes % complete from that status" do
          expect(work_package.done_ratio).to eq(30)
        end
      end
    end
  end

  describe "creating labels typed into the work package" do
    let(:role) do
      create(:project_role,
             permissions: %i[view_work_packages add_work_packages edit_work_packages])
    end
    let(:attributes) { { subject: "Labelled", project:, label_names: %w[charlie Alpha bravo] } }
    let(:saved_work_package) { WorkPackage.find_by!(subject: "Labelled") }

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

      it "fails with a labels error and persists nothing" do
        expect(service_result).to be_failure
        expect(service_result.errors.symbols_for(:labels)).to contain_exactly(:blank)
        expect(WorkPackage.where(subject: "Labelled")).not_to exist
      end
    end
  end

  describe "versions, target versions and observed in versions" do
    let!(:version1) { create(:version, project:) }
    let!(:version2) { create(:version, project:) }

    context "with multiple target_versions", with_settings: { work_package_multiple_versions: false } do
      let(:attributes) do
        { subject: "test wp", project:, target_version_ids: [version1.id, version2.id] }
      end

      it { expect(service_result).to be_failure }

      it "fails with appropriate message" do
        expect(service_result.message).to eq "Target Versions can only hold a single value."
      end
    end

    context "with target_version_ids" do
      let(:attributes) do
        { subject: "test wp", project:, target_version_ids: [version1.id] }
      end

      it { expect(service_result).to be_success }

      it "sets target versions" do
        service_result
        expect(new_work_package.target_versions).to contain_exactly(version1)
      end
    end

    context "with observed_in_version_ids" do
      let(:attributes) do
        { subject: "test wp", project:, observed_in_version_ids: [version1.id] }
      end

      it { expect(service_result).to be_success }

      it "does not change target versions" do
        service_result
        expect(new_work_package.target_versions).to be_empty
      end

      it "sets observed in versions" do
        service_result
        expect(new_work_package.observed_in_versions).to contain_exactly(version1)
      end
    end

    context "with non-assignable version IDs" do
      let(:other_version) { create(:version) }
      let(:attributes) do
        { subject: "test wp", project:, target_version_ids: [other_version.id] }
      end

      it { expect(service_result).to be_success }

      it "drops the unnassignable version" do
        expect(new_work_package.target_versions).to be_empty
      end
    end
  end

  describe "generating the subject from a pattern containing labels" do
    let(:type) do
      create(:type, patterns: { subject: { blueprint: "Labeled: {{labels}}", enabled: true } })
    end
    let(:frontend_label) { create(:label, name: "Frontend") }
    let(:bug_label) { create(:label, name: "Bug") }
    let(:attributes) do
      { project:, type:, status: default_status, priority: default_priority, label_ids: [frontend_label.id, bug_label.id] }
    end

    it "includes the labels assigned on creation" do
      expect(service_result).to be_success
      expect(new_work_package.reload.subject).to eq("Labeled: Frontend, Bug")
    end
  end

  describe "generating the subject from a pattern when the project resolves the type to a variant" do
    let(:family_root) do
      create(:type, name: "Family root", patterns: { subject: { blueprint: "Root subject", enabled: true } })
    end
    let(:variant) do
      create(:type_variant, type: family_root, variant_name: "Variant").tap do |named|
        link_configuration(named, aspect: TypeVariant::DEFAULTS)
      end
    end
    let(:project) { create(:project, types: [variant, default_type]) }
    let(:attributes) { { project:, type: family_root, status: default_status, priority: default_priority } }

    context "when the variant inherits the root's defaults" do
      it "applies the root's blueprint" do
        expect(service_result).to be_success
        expect(new_work_package.subject).to eq("Root subject")
      end
    end

    context "when the variant owns its defaults" do
      before do
        unlink_configuration(variant, aspect: TypeVariant::DEFAULTS)
        variant.update!(patterns: { subject: { blueprint: "Variant subject", enabled: true } })
      end

      it "applies the variant's blueprint" do
        expect(service_result).to be_success
        expect(new_work_package.subject).to eq("Variant subject")
      end
    end
  end
end
