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

# Mechanism-agnostic behavior net for "artefacts are produced when a work package's
# status changes". Drives real status changes through WorkPackages::UpdateService and
# asserts the observable outcomes. These assertions were green against the legacy
# WorkPackages::WorkflowJob and must stay green now that the seeded automation drives
# it instead -- that equivalence is the point of the net.
RSpec.describe "Artefacts on work package status change", type: :model do
  include ActiveJob::TestHelper

  shared_let(:status_new) { create(:status, name: "New") }
  shared_let(:status_approved) { create(:status, name: "Approved") }
  shared_let(:type) { create(:type, name: "Deliverable") }
  shared_let(:default_priority) { create(:default_priority) }
  shared_let(:role) do
    create(:project_role, permissions: %i[view_work_packages edit_work_packages add_work_packages])
  end
  shared_let(:project) { create(:project, name: "Important Project", types: [type]) }
  shared_let(:user) { create(:user, member_with_roles: { project => role }) }
  shared_let(:workflow) do
    create(:workflow, type:, role:, old_status: status_new, new_status: status_approved)
  end

  shared_let(:work_package) do
    create(:work_package, project:, type:, status: status_new, subject: "A deliverable", author: user)
  end

  before do
    login_as(user)
    BasicData::AutomationSeeder.new.seed!
  end

  context "when the type variant has artefact export enabled in attachment mode" do
    before { type.default_variant.update!(artefact_export_mode: Type::ArtefactExport::ATTACHMENT) }

    it "attaches the generated PDF, attributed to the user who changed the status" do
      expect do
        perform_enqueued_jobs do
          WorkPackages::UpdateService.new(user:, model: work_package).call(status: status_approved)
        end
      end.to change { work_package.reload.attachments.count }.by(1)

      attachment = work_package.attachments.last
      expect(attachment.content_type).to eq("application/pdf")
      expect(attachment.filename).to end_with(".pdf")
      expect(attachment.author).to eq(user)
    end

    it "journalizes the work package so the attachment shows up in the activity" do
      expect do
        perform_enqueued_jobs do
          WorkPackages::UpdateService.new(user:, model: work_package).call(status: status_approved)
        end
      end.to change { work_package.reload.journals.count }

      expect(work_package.last_journal.attachable_journals.map(&:attachment))
        .to include(work_package.attachments.last)
    end

    it "does not produce an artefact when a non-status attribute changes" do
      expect do
        perform_enqueued_jobs do
          WorkPackages::UpdateService.new(user:, model: work_package).call(subject: "Renamed")
        end
      end.not_to change { work_package.reload.attachments.count }
    end

    it "does not produce an artefact on creation" do
      expect do
        perform_enqueued_jobs do
          create(:work_package, project:, type:, status: status_new, author: user)
        end
      end.not_to change(Attachment, :count)
    end

    it "does not produce an artefact when journal event callbacks are suppressed" do
      expect do
        Journal::EventConfiguration.with(false) do
          perform_enqueued_jobs do
            WorkPackages::UpdateService.new(user:, model: work_package).call(status: status_approved)
          end
        end
      end.not_to change { work_package.reload.attachments.count }
    end
  end

  context "when the type variant uses file link mode" do
    shared_let(:storage) { create(:nextcloud_storage_with_local_connection) }
    shared_let(:project_storage) { create(:project_storage, :as_automatically_managed, project:, storage:) }

    before do
      type.default_variant.update!(artefact_export_mode: Type::ArtefactExport::FILE_LINK)
      allow(Storages::UploadFileService).to receive(:call).and_return(ServiceResult.success(result: nil))
    end

    it "uploads the generated PDF to the project storage without creating a local attachment" do
      perform_enqueued_jobs do
        WorkPackages::UpdateService.new(user:, model: work_package).call(status: status_approved)
      end

      expect(work_package.reload.attachments.count).to eq(0)
      expect(Storages::UploadFileService)
        .to have_received(:call)
        .with(container: work_package,
              project_storage:,
              file_path: type.name,
              filename: /\.pdf\z/,
              file_data: instance_of(StringIO))
    end
  end

  context "when the work package is the project's creation wizard artefact" do
    let(:upload_service) do
      instance_double(Projects::CreationWizard::UploadArtefactService, call: ServiceResult.success(result: nil))
    end

    before do
      type.default_variant.update!(artefact_export_mode: Type::ArtefactExport::ATTACHMENT)
      project.update!(project_creation_wizard_artifact_work_package_id: work_package.id)
      allow(Projects::CreationWizard::UploadArtefactService).to receive(:new).and_return(upload_service)
      allow(WorkPackages::TypeArtefactExport::ExportOnStatusChangeService).to receive(:new).and_call_original
    end

    it "re-uploads the wizard artefact and skips the type export" do
      perform_enqueued_jobs do
        WorkPackages::UpdateService.new(user:, model: work_package).call(status: status_approved)
      end

      expect(Projects::CreationWizard::UploadArtefactService).to have_received(:new)
      expect(WorkPackages::TypeArtefactExport::ExportOnStatusChangeService).not_to have_received(:new)
    end
  end
end
