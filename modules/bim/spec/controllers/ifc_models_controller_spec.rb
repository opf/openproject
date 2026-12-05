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

RSpec.describe Bim::IfcModels::IfcModelsController do
  let(:project) do
    create(:project,
           enabled_module_names: %w[bim],
           identifier: "project-a")
  end
  let(:other_project) do
    create(:project,
           enabled_module_names: %w[bim],
           identifier: "project-b")
  end
  let(:user) do
    create(:user,
           member_with_permissions: {
             project => %i[view_ifc_models manage_ifc_models]
           })
  end
  let!(:other_project_ifc_model) { create(:ifc_model, project: other_project) }

  before do
    login_as(user)
  end

  describe "#direct_upload_finished" do
    let(:pending_attachment) { create(:pending_direct_upload, author: user, container: nil, filename: "model.ifc") }
    let!(:pending_upload) do
      Bim::IfcModels::PendingUpload.create!(attachment: pending_attachment, project:, title: "My model", is_default: true)
    end
    let(:token_payload) do
      {
        attachment_id: pending_attachment.id,
        project_id: project.id,
        user_id: user.id
      }
    end
    let(:du_token) { sign_callback(token_payload) }

    def sign_callback(payload)
      purpose = Bim::IfcModels::IfcModelsController::DIRECT_UPLOAD_CALLBACK_PURPOSE

      Rails.application.message_verifier(purpose).generate(
        payload,
        purpose:,
        expires_in: OpenProject::Configuration.fog_direct_upload_expires_in.to_i.seconds
      )
    end

    def finish_upload(token = du_token)
      get :direct_upload_finished,
          params: {
            project_id: project.identifier,
            key: "uploads/attachment/file/#{pending_attachment.id}/model.ifc",
            du_token: token
          }
    end

    before do
      allow(Attachments::FinishDirectUploadJob).to receive(:perform_later)
      allow_any_instance_of(Bim::IfcModels::BaseContract).to receive(:ifc_attachment_is_ifc).and_return true # rubocop:disable RSpec/AnyInstance
    end

    shared_examples "rejects the callback" do
      it "creates no model and redirects back to the form" do
        expect { finish_upload }.not_to change(Bim::IfcModels::IfcModel, :count)

        expect(response).to redirect_to(action: :new)
        expect(flash[:error]).to eq("Direct upload failed.")
        expect(Attachments::FinishDirectUploadJob).not_to have_received(:perform_later)
      end
    end

    it "creates the model with the stored title and default flag and removes the pending upload" do
      expect { finish_upload }.to change(Bim::IfcModels::IfcModel, :count).by(1)

      model = Bim::IfcModels::IfcModel.last
      expect(model).to have_attributes(title: "My model", is_default: true, project:)
      expect(model.ifc_attachment).to eq(pending_attachment)
      expect(Bim::IfcModels::PendingUpload).not_to exist(pending_upload.id)
      expect(response).to redirect_to(action: :index)
      expect(Attachments::FinishDirectUploadJob)
        .to have_received(:perform_later).with(pending_attachment.id, allowlist: false)
    end

    context "when the stored default flag is false" do
      before { pending_upload.update!(is_default: false) }

      it "creates a non-default model" do
        finish_upload

        expect(Bim::IfcModels::IfcModel.last.is_default).to be(false)
      end
    end

    context "when no attributes were stored for the upload" do
      before { pending_upload.destroy! }

      it_behaves_like "rejects the callback"
    end

    context "when the attributes were stored for another project" do
      before { pending_upload.update!(project: other_project) }

      it_behaves_like "rejects the callback"
    end

    context "with a tampered token" do
      let(:du_token) { "tampered-token" }

      it_behaves_like "rejects the callback"
    end

    context "without a token" do
      let(:du_token) { nil }

      it_behaves_like "rejects the callback"
    end

    context "with a token issued for another user" do
      let(:token_payload) { super().merge(user_id: create(:user).id) }

      it_behaves_like "rejects the callback"
    end

    context "with a token issued for another project" do
      let(:token_payload) { super().merge(project_id: other_project.id) }

      it_behaves_like "rejects the callback"
    end

    context "with a token trying to claim another user's upload" do
      let(:victim_attachment) { create(:pending_direct_upload, author: create(:user), container: nil, filename: "victim.ifc") }
      let(:token_payload) { super().merge(attachment_id: victim_attachment.id) }

      before do
        Bim::IfcModels::PendingUpload.create!(attachment: victim_attachment, project:, title: "Victim")
      end

      it_behaves_like "rejects the callback"
    end

    context "with an expired token" do
      it "rejects the callback" do
        token = du_token

        travel(OpenProject::Configuration.fog_direct_upload_expires_in.to_i.seconds + 1.minute) do
          expect { finish_upload(token) }.not_to change(Bim::IfcModels::IfcModel, :count)
        end

        expect(response).to redirect_to(action: :new)
      end
    end

    context "when the callback is replayed" do
      it "creates only one model" do
        finish_upload

        expect { finish_upload }.not_to change(Bim::IfcModels::IfcModel, :count)
        expect(response).to redirect_to(action: :new)
        expect(Attachments::FinishDirectUploadJob).to have_received(:perform_later).once
      end
    end

    context "when the model cannot be created" do
      before do
        allow_any_instance_of(Bim::IfcModels::BaseContract).to receive(:ifc_attachment_is_ifc) do |contract| # rubocop:disable RSpec/AnyInstance
          contract.errors.add(:base, "Not an IFC file")
        end
      end

      it "removes the attachment together with its pending upload" do
        expect { finish_upload }.not_to change(Bim::IfcModels::IfcModel, :count)

        expect(Attachment).not_to exist(pending_attachment.id)
        expect(Bim::IfcModels::PendingUpload).not_to exist(pending_upload.id)
        expect(response).to redirect_to(action: :new)
      end
    end
  end

  describe "#destroy" do
    it "returns not found and does not delete an IFC model from another project" do
      delete :destroy,
             params: {
               project_id: project.identifier,
               id: other_project_ifc_model.id
             }

      expect(response).to have_http_status(:not_found)
      expect(Bim::IfcModels::IfcModel.exists?(other_project_ifc_model.id)).to be(true)
    end
  end
end
