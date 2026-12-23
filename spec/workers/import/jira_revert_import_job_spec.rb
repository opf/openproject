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

RSpec.describe Import::JiraRevertImportJob do
  subject(:job) { described_class.new(jira_import.id) }

  let(:jira) { create(:jira) }
  let(:author) { create(:admin) }
  let(:jira_import) { create(:jira_import, jira:, author:) }

  before do
    job.instance_variable_set(:@jira_import, jira_import)
    job.instance_variable_set(:@user, author)
  end

  def reference_for(entity, entity_class, uses_existing: false, import: jira_import)
    create(:jira_open_project_reference,
           jira_import: import,
           op_entity_class: entity_class,
           op_entity_id: entity.id.to_s,
           uses_existing:)
  end

  # The state machine only allows :reverted and :revert_error while reverting
  def transition_to_reverting
    allow(Import::JiraImportStateMachine).to receive(:enqueued_job_id).and_return("stubbed-job-id")
    login_as(author)

    %w[instance_meta_fetching instance_meta_done configuring projects_meta_fetching
       projects_meta_done importing imported reverting].each do |state|
      jira_import.transition_to!(state)
    end
  end

  describe "#delete_projects" do
    let(:project) { create(:project) }
    let!(:reference) { reference_for(project, "Project") }

    it "deletes the referenced project" do
      expect { job.send(:delete_projects) }.to change(Project, :count).by(-1)
      expect(Project).not_to exist(project.id)
    end

    it "deletes the sprints of the project and unassigns them elsewhere" do
      sprint = create(:sprint, project:)
      create(:sprint_goal, sprint:, project:)
      outside_work_package = create(:work_package, sprint:)

      expect { job.send(:delete_projects) }.to change(Sprint, :count).by(-1).and change(SprintGoal, :count).by(-1)
      expect(outside_work_package.reload.sprint).to be_nil
    end

    context "when another import reuses a sprint of the project" do
      let(:other_import) { create(:jira_import, jira:, author:) }
      let(:other_project) { create(:project) }
      let(:sprint) { create(:sprint, project:) }
      let!(:other_work_package) { create(:work_package, project: other_project, sprint:) }

      before do
        create(:work_package, project:, sprint:)
        reference_for(sprint, "Sprint")
        reference_for(sprint, "Sprint", uses_existing: true, import: other_import)
      end

      it "moves the sprint to the project still using it" do
        expect { job.send(:delete_projects) }.not_to change(Sprint, :count)
        expect(sprint.reload.project).to eq(other_project)
        expect(other_work_package.reload.sprint).to eq(sprint)
      end

      context "when the sprint and a sprint of the other project are active" do
        let(:sprint) do
          create(:sprint, :active, project: other_project)
          create(:sprint, :active, project:)
        end

        it "allows multiple active sprints in the other project" do
          job.send(:delete_projects)

          expect(sprint.reload.project).to eq(other_project)
          expect(other_project.reload.allow_multiple_active_sprints?).to be(true)
        end
      end

      context "when no work package outside the reverted projects is left in it" do
        let!(:other_work_package) { nil }

        it "deletes the sprint" do
          expect { job.send(:delete_projects) }.to change(Sprint, :count).by(-1)
        end
      end
    end

    context "when the project is already gone" do
      let(:other_project) { create(:project) }
      let!(:other_reference) { reference_for(other_project, "Project") }

      before { project.destroy }

      it "skips the dangling reference and keeps deleting the remaining ones" do
        expect { job.send(:delete_projects) }.not_to raise_error
        expect(Project).not_to exist(other_project.id)
      end
    end

    context "when the delete service fails with a message mentioning 'not found!'" do
      before do
        service = instance_double(Projects::DeleteService,
                                  call: ServiceResult.failure(message: "Parent project not found!"))
        allow(Projects::DeleteService).to receive(:new).and_return(service)
      end

      it "raises instead of mistaking the failure for a dangling reference" do
        expect { job.send(:delete_projects) }.to raise_error(RuntimeError, /Parent project not found!/)
      end
    end

    context "when the project existed before the import" do
      let(:pre_existing_project) { create(:project) }
      let!(:pre_existing_reference) { reference_for(pre_existing_project, "Project", uses_existing: true) }

      it "keeps it" do
        job.send(:delete_projects)

        expect(Project).to exist(pre_existing_project.id)
      end
    end

    context "when another import references a project" do
      let(:other_import) { create(:jira_import, jira:, author:) }
      let(:other_project) { create(:project) }
      let!(:other_reference) { reference_for(other_project, "Project", import: other_import) }

      it "leaves it alone" do
        job.send(:delete_projects)

        expect(Project).to exist(other_project.id)
      end
    end
  end

  describe "#delete_types_statuses_and_issue_priorities" do
    let!(:type) { create(:type) }
    let!(:status) { create(:status) }
    let!(:priority) { create(:priority) }

    before do
      reference_for(type, "Type")
      reference_for(status, "Status")
      reference_for(priority, "IssuePriority")
    end

    it "deletes all three kinds of entity" do
      job.send(:delete_types_statuses_and_issue_priorities)

      expect(Type).not_to exist(type.id)
      expect(Status).not_to exist(status.id)
      expect(IssuePriority).not_to exist(priority.id)
    end

    context "when a status is already gone" do
      before { status.destroy }

      it "skips the dangling reference and keeps deleting the remaining ones" do
        expect { job.send(:delete_types_statuses_and_issue_priorities) }.not_to raise_error
        expect(Type).not_to exist(type.id)
      end
    end

    context "when the type's workflow starts in the imported status, as the import sets it up" do
      let!(:status) { create(:status) }
      let!(:type) { create(:type, default_status: status) }

      it "deletes the type, its workflow and the status" do
        workflow = type.default_variant.workflow

        job.send(:delete_types_statuses_and_issue_priorities)

        expect(Type).not_to exist(type.id)
        expect(Workflow).not_to exist(workflow.id)
        expect(Status).not_to exist(status.id)
      end

      context "when the type was moved to a workflow older than the import" do
        let(:older_workflow) { create(:named_workflow, default_status: status) }

        before do
          older_workflow.update_column(:created_at, jira_import.created_at - 1.day)
          type.default_variant.update!(workflow: older_workflow)
        end

        it "keeps that workflow and the status it starts in" do
          job.send(:delete_types_statuses_and_issue_priorities)

          expect(Type).not_to exist(type.id)
          expect(Workflow).to exist(older_workflow.id)
          expect(Status).to exist(status.id)
        end
      end

      context "when another type uses the workflow too" do
        let!(:other_type) { create(:type) }

        before { other_type.default_variant.update!(workflow: type.default_variant.workflow) }

        it "keeps the workflow and the status it starts in" do
          job.send(:delete_types_statuses_and_issue_priorities)

          expect(Type).not_to exist(type.id)
          expect(other_type.default_variant.reload.workflow.default_status).to eq(status)
        end
      end
    end

    context "when a workflow outside the import starts in the imported status" do
      before { create(:named_workflow, default_status: status) }

      it "keeps the status and deletes the rest" do
        job.send(:delete_types_statuses_and_issue_priorities)

        expect(Status).to exist(status.id)
        expect(Type).not_to exist(type.id)
        expect(IssuePriority).not_to exist(priority.id)
      end
    end

    context "when a workflow outside the import has transitions to the imported status" do
      let!(:transition) { create(:status_transition, new_status: status) }

      it "keeps the status and the transitions and deletes the rest" do
        job.send(:delete_types_statuses_and_issue_priorities)

        expect(Status).to exist(status.id)
        expect(Workflows::StatusTransition).to exist(transition.id)
        expect(Type).not_to exist(type.id)
        expect(IssuePriority).not_to exist(priority.id)
      end
    end

    context "when a type existed before the import" do
      let!(:pre_existing_type) { create(:type) }

      before { reference_for(pre_existing_type, "Type", uses_existing: true) }

      it "keeps it" do
        job.send(:delete_types_statuses_and_issue_priorities)

        expect(Type).to exist(pre_existing_type.id)
      end
    end

    context "when they are still used by a work package outside the import" do
      before { create(:work_package, type:, status:, priority:) }

      it "keeps them" do
        job.send(:delete_types_statuses_and_issue_priorities)

        expect(Type).to exist(type.id)
        expect(Status).to exist(status.id)
        expect(IssuePriority).to exist(priority.id)
      end
    end
  end

  describe "#delete_users" do
    let(:user) { create(:user) }
    let!(:reference) { reference_for(user, "User") }

    it "marks the user as deleted and hands the deletion over to a background job" do
      expect { job.send(:delete_users) }.to enqueue_job(Principals::DeleteJob)
      expect(user.reload).to be_deleted
    end

    it "deletes the user regardless of Setting.users_deletable_by_admins" do
      allow(Setting).to receive(:users_deletable_by_admins?).and_return(false)

      expect { job.send(:delete_users) }.to enqueue_job(Principals::DeleteJob)
    end

    context "when the user is already gone" do
      before { user.destroy }

      it "skips the dangling reference" do
        expect { job.send(:delete_users) }.not_to raise_error
      end
    end

    context "when the user existed before the import" do
      let(:pre_existing_user) { create(:user) }

      before { reference_for(pre_existing_user, "User", uses_existing: true) }

      it "keeps it" do
        job.send(:delete_users)

        expect(pre_existing_user.reload).to be_active
      end
    end
  end

  describe "#delete_groups" do
    let(:group) { create(:group) }
    let!(:reference) { reference_for(group, "Group") }

    it "marks the group as deleted and hands the deletion over to a background job" do
      expect { job.send(:delete_groups) }.to enqueue_job(Principals::DeleteJob)
      expect(group.reload).to be_deleted
    end

    context "when the group is already gone" do
      before { group.destroy }

      it "skips the dangling reference" do
        expect { job.send(:delete_groups) }.not_to raise_error
      end
    end
  end

  describe "#delete_project_roles" do
    let(:project_role) { create(:project_role) }
    let!(:reference) { reference_for(project_role, "ProjectRole") }

    it "deletes the referenced role" do
      expect { job.send(:delete_project_roles) }.to change(ProjectRole, :count).by(-1)
    end

    context "when the role is already gone" do
      before { project_role.destroy }

      it "skips the dangling reference" do
        expect { job.send(:delete_project_roles) }.not_to raise_error
      end
    end
  end

  describe "#delete_custom_fields" do
    let(:custom_field) { create(:work_package_custom_field) }
    let!(:reference) { reference_for(custom_field, "WorkPackageCustomField") }

    it "deletes the referenced custom field" do
      expect { job.send(:delete_custom_fields) }.to change(WorkPackageCustomField, :count).by(-1)
    end

    context "when the custom field is already gone" do
      before { custom_field.destroy }

      it "skips the dangling reference" do
        expect { job.send(:delete_custom_fields) }.not_to raise_error
      end
    end

    context "when the custom field existed before the import" do
      let(:pre_existing_custom_field) { create(:work_package_custom_field) }

      before { reference_for(pre_existing_custom_field, "WorkPackageCustomField", uses_existing: true) }

      it "keeps it" do
        job.send(:delete_custom_fields)

        expect(WorkPackageCustomField).to exist(pre_existing_custom_field.id)
      end
    end
  end

  describe "#delete_labels" do
    let(:label) { create(:label) }
    let!(:reference) { reference_for(label, "Label") }

    it "deletes the referenced label" do
      expect { job.send(:delete_labels) }.to change(Label, :count).by(-1)
    end

    context "when the label is already gone" do
      before { label.destroy }

      it "skips the dangling reference" do
        expect { job.send(:delete_labels) }.not_to raise_error
      end
    end

    context "when the label existed before the import" do
      let(:pre_existing_label) { create(:label) }

      before { reference_for(pre_existing_label, "Label", uses_existing: true) }

      it "keeps it" do
        job.send(:delete_labels)

        expect(Label).to exist(pre_existing_label.id)
      end
    end

    context "when the label is still attached to a work package outside the import" do
      let(:work_package) { create(:work_package) }

      before { create(:labeling, label:, labelable: work_package) }

      it "keeps it" do
        job.send(:delete_labels)

        expect(Label).to exist(label.id)
      end
    end
  end

  describe "#delete_references" do
    let(:other_import) { create(:jira_import, jira:, author:) }

    before do
      reference_for(create(:project), "Project")
      reference_for(create(:user), "User", uses_existing: true)
      reference_for(create(:project), "Project", import: other_import)
    end

    it "deletes all references of the import, including the ones for pre-existing entities" do
      job.send(:delete_references)

      expect(Import::JiraOpenProjectReference.where(jira_import_id: jira_import.id)).to be_empty
    end

    it "keeps the references of other imports" do
      job.send(:delete_references)

      expect(Import::JiraOpenProjectReference.where(jira_import_id: other_import.id).count).to eq(1)
    end
  end

  describe "#delete_jira_objects" do
    let!(:jira_user) { create(:jira_user, jira_import:) }

    before { transition_to_reverting }

    it "destroys the imported jira objects" do
      expect { job.send(:delete_jira_objects) }.to change(Import::JiraUser, :count).by(-1)
    end

    it "completes the revert" do
      job.send(:delete_jira_objects)

      expect(jira_import.reload.current_state).to eq("reverted")
    end
  end

  describe "#each_iteration" do
    before { transition_to_reverting }

    it "records the completed step as the job cursor" do
      job.each_iteration(:delete_references, jira_import.id)

      expect(jira_import.get_job_cursor(job)).to eq("delete_references")
    end
  end

  context "when a revert step fails" do
    let!(:reference) { reference_for(create(:project), "Project") }

    before do
      transition_to_reverting
      service = instance_double(Projects::DeleteService,
                                call: ServiceResult.failure(message: "Something went wrong"))
      allow(Projects::DeleteService).to receive(:new).and_return(service)

      described_class.perform_now(jira_import.id)
    end

    it "transitions the import to revert_error, recording the failing step" do
      expect(jira_import.reload.current_state).to eq("revert_error")
      expect(jira_import.last_transition.metadata)
        .to include("error" => "Something went wrong", "revert_step" => "delete_projects")
    end

    it "stops before the remaining steps" do
      expect(Import::JiraOpenProjectReference).to exist(reference.id)
    end

    it "does not record a job cursor" do
      expect(jira_import.get_job_cursor(job)).to be_nil
    end
  end

  context "when the revert's cursor cannot be read" do
    before do
      transition_to_reverting
      allow(Import::JiraImport).to receive(:find).and_return(jira_import)
      allow(jira_import).to receive(:get_job_cursor).and_raise("Cursor unreadable")

      described_class.perform_now(jira_import.id)
    end

    it "transitions the import to revert_error without a failing step" do
      expect(jira_import.reload.current_state).to eq("revert_error")
      expect(jira_import.last_transition.metadata).to include("error" => "Cursor unreadable")
      expect(jira_import.last_transition.metadata).not_to have_key("revert_step")
    end
  end

  describe "#perform" do
    let(:project) { create(:project, no_types: true) }

    before { transition_to_reverting }

    context "with type variants" do
      let(:type) { create(:type) }
      let(:form_configuration) { create(:form_configuration) }
      let(:workflow) { create(:named_workflow) }
      let(:variant) { create(:project_owned_type_variant, type:, project:, form_configuration:, workflow:) }

      subject(:perform) { described_class.perform_now(jira_import.id) }

      before do
        create(:project_type, project:, type:, variant:)

        reference_for(project, "Project")
        reference_for(variant, "TypeVariant")
      end

      context "when the import created a form and workflow" do
        before do
          reference_for(form_configuration, "FormConfiguration")
          reference_for(workflow, "Workflow")
        end

        it "deletes the variant with its form and workflow" do
          expect { perform }
            .to change(Project, :count).by(-1)
            .and change(TypeVariant, :count).by(-1)
            .and change(FormConfiguration, :count).by(-1)
            .and change(Workflow, :count).by(-1)
          expect(jira_import.reload.current_state).to eq("reverted")
          expect(TypeVariant).not_to exist(variant.id)
          expect(FormConfiguration).not_to exist(form_configuration.id)
          expect(Workflow).not_to exist(workflow.id)
        end

        context "when form and workflow are used elsewhere" do
          before { create(:project_owned_type_variant, type:, form_configuration:, workflow:) }

          it "keeps the form and workflow" do
            expect { perform }
              .to change(Project, :count).by(-1)
              .and change(TypeVariant, :count).by(-1)
              .and not_change(FormConfiguration, :count)
              .and not_change(Workflow, :count)
            expect(jira_import.reload.current_state).to eq("reverted")
            expect(TypeVariant).not_to exist(variant.id)
            expect(FormConfiguration).to exist(form_configuration.id)
            expect(Workflow).to exist(workflow.id)
          end
        end
      end

      context "when form and workflow are already gone" do
        before do
          reference_for(form_configuration, "FormConfiguration")
          reference_for(workflow, "Workflow")
          default_variant = type.default_variant
          variant.update!(form_configuration: default_variant.form_configuration, workflow: default_variant.workflow)
          form_configuration.reload.destroy!
          workflow.reload.destroy!
        end

        it "skips them for the revert" do
          expect { perform }
            .to change(Project, :count).by(-1)
            .and change(TypeVariant, :count).by(-1)
            .and not_change(FormConfiguration, :count)
            .and not_change(Workflow, :count)
          expect(jira_import.reload.current_state).to eq("reverted")
          expect(TypeVariant).not_to exist(variant.id)
        end
      end

      context "when the import used an existing form and workflow" do
        before do
          reference_for(form_configuration, "FormConfiguration", uses_existing: true)
          reference_for(workflow, "Workflow", uses_existing: true)
        end

        it "keeps the form and workflow" do
          expect { perform }
            .to change(Project, :count).by(-1)
            .and change(TypeVariant, :count).by(-1)
            .and not_change(FormConfiguration, :count)
            .and not_change(Workflow, :count)
          expect(jira_import.reload.current_state).to eq("reverted")
          expect(TypeVariant).not_to exist(variant.id)
          expect(FormConfiguration).to exist(form_configuration.id)
          expect(Workflow).to exist(workflow.id)
        end
      end
    end
  end

  describe "#progress" do
    it "is 0 while no step has been completed" do
      expect(job.progress).to eq({ current: 0, percentage: 0, total: 10 })
    end

    it "grows with every completed step" do
      jira_import.set_job_cursor(job, :delete_projects)
      expect(job.progress).to eq({ current: 1, percentage: 10, total: 10 })

      jira_import.set_job_cursor(job, :delete_jira_objects)
      expect(job.progress).to eq({ current: 10, percentage: 100, total: 10 })
    end
  end

  describe "#build_enumerator" do
    it "starts at the first step for a fresh revert" do
      enumerator = job.build_enumerator(jira_import.id, cursor: nil)

      expect(enumerator.next).to eq([:delete_projects, 0])
    end

    it "resumes after the last completed step" do
      jira_import.set_job_cursor(job, :delete_type_variant_configurations)

      enumerator = job.build_enumerator(jira_import.id, cursor: nil)

      expect(enumerator.next).to eq([:delete_types_statuses_and_issue_priorities, 2])
    end
  end
end
