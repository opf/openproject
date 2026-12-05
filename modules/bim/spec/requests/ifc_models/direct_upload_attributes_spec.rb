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
require_module_spec_helper

RSpec.describe "IFC model direct upload endpoints", :skip_csrf, :with_direct_uploads do
  shared_let(:project) { create(:project, enabled_module_names: %w[bim]) }
  shared_let(:other_project) { create(:project, enabled_module_names: %w[bim]) }
  shared_let(:user) do
    create(:user,
           member_with_permissions: {
             project => %i[view_ifc_models manage_ifc_models]
           })
  end
  shared_let(:manager_elsewhere) do
    create(:user,
           member_with_permissions: {
             project => %i[view_ifc_models],
             other_project => %i[view_ifc_models manage_ifc_models]
           })
  end

  let(:current_user) { user }
  let(:pending_attachment) { create(:pending_direct_upload, author: current_user, container: nil, filename: "model.ifc") }

  shared_examples "denies users without manage_ifc_models in the project" do
    context "when user is not logged in" do
      it "requires login" do
        post path, request_params
        expect(last_response).to have_http_status(:found)
      end
    end

    context "when the user may only manage IFC models in another project" do
      let(:current_user) { manager_elsewhere }

      before { login_as(current_user) }

      it "is forbidden" do
        post path, request_params
        expect(last_response).to have_http_status(:forbidden)
      end
    end
  end

  describe "POST /projects/:project_id/ifc_models/validate_direct_upload_file" do
    let(:path) { validate_direct_upload_file_bcf_project_ifc_models_path(project_id: project.id) }
    let(:request_params) { { fileSize: "1024" } }

    it_behaves_like "denies users without manage_ifc_models in the project"

    context "when user is logged in" do
      before { login_as(current_user) }

      it "accepts a file within the maximum size" do
        post path, request_params
        expect(last_response).to have_http_status(:no_content)
      end

      context "and the upload exceeds the maximum size", with_settings: { attachment_max_size: 1 } do
        it "returns a 422" do
          post path, { fileSize: "113328073" }

          expect(last_response).to have_http_status(:unprocessable_content)
          expect(parse_json(last_response.body)).to eq({ "error" => "IFC model is too large (maximum size is 1024 Bytes)." })
        end
      end
    end
  end

  describe "POST /projects/:project_id/ifc_models/set_direct_upload_attributes" do
    let(:path) { set_direct_upload_attributes_bcf_project_ifc_models_path(project_id: project.id) }
    let(:request_params) do
      { attachment_id: pending_attachment.id, title: "Building", isDefault: "true", fileSize: "1024" }
    end

    it_behaves_like "denies users without manage_ifc_models in the project"

    it "stores nothing when denied" do
      login_as(manager_elsewhere)
      post path, request_params

      expect(Bim::IfcModels::PendingUpload.count).to eq 0
    end

    context "when user is logged in" do
      before { login_as(current_user) }

      it "stores title and default flag for the upload" do
        post path, request_params

        expect(last_response).to have_http_status(:no_content)
        expect(Bim::IfcModels::PendingUpload.sole)
          .to have_attributes(attachment_id: pending_attachment.id, project_id: project.id,
                              title: "Building", is_default: true)
      end

      it "overwrites the stored attributes when called again" do
        post path, request_params
        post path, request_params.merge(title: "Renamed", isDefault: "false")

        expect(Bim::IfcModels::PendingUpload.sole).to have_attributes(title: "Renamed", is_default: false)
      end

      it "caps overly long titles" do
        post path, request_params.merge(title: "a" * 1000)

        expect(Bim::IfcModels::PendingUpload.sole.title.length).to eq Bim::IfcModels::PendingUpload::TITLE_MAX_LENGTH
      end

      it "does not write to the session" do
        post path, request_params

        expect(last_request.env["rack.session"].keys.grep(/pending_ifc_model/)).to be_empty
      end

      shared_examples "an upload the user may not set attributes for" do
        it "returns not found and stores nothing" do
          post path, request_params.merge(attachment_id: attachment.id)

          expect(last_response).to have_http_status(:not_found)
          expect(Bim::IfcModels::PendingUpload.count).to eq 0
        end
      end

      context "with another user's pending upload" do
        let(:attachment) { create(:pending_direct_upload, author: create(:user), container: nil) }

        it_behaves_like "an upload the user may not set attributes for"
      end

      context "with an upload that was already completed" do
        let(:attachment) { create(:attachment, author: current_user, container: nil) }

        it_behaves_like "an upload the user may not set attributes for"
      end

      context "with an upload already claimed by a model" do
        let(:ifc_model) { create(:ifc_model, project:) }
        let(:attachment) do
          pending_attachment.tap do |a|
            a.update_columns(container_id: ifc_model.id, container_type: ifc_model.class.name)
          end
        end

        it_behaves_like "an upload the user may not set attributes for"
      end

      context "and the upload exceeds the maximum size", with_settings: { attachment_max_size: 1 } do
        it "returns a 422 and stores nothing" do
          post path, request_params.merge(fileSize: "113328073")

          expect(last_response).to have_http_status(:unprocessable_content)
          expect(parse_json(last_response.body)).to eq({ "error" => "IFC model is too large (maximum size is 1024 Bytes)." })
          expect(Bim::IfcModels::PendingUpload.count).to eq 0
        end
      end
    end
  end
end
