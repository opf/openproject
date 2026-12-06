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

RSpec.describe "Service portal", :skip_csrf, type: :rails_request, with_flag: { service_portal: true, helpdesk: true } do
  let(:type) { create(:type) }
  let(:project) { create(:project, public: false, types: [type], enabled_module_names: %w[work_package_tracking helpdesk]) }
  let(:user) { create(:user, member_with_permissions: { project => %i[view_project view_work_packages add_work_packages] }) }
  let(:admin) { create(:admin) }
  let(:request_form) { ITSM::RequestForm.create!(name: "Report a defect", project:, type:, ask_for_location: true) }
  let(:attributes) { { subject: "Damaged door", description: "The hinge is loose.", location: "Second floor" } }

  before do
    create(:default_status)
    create(:default_priority)
    type.default_variant.update!(itsm_portal_configuration: { enabled: true })
  end

  it "lets an admin edit the portal information displayed to requesters" do
    login_as(admin)
    patch itsm_admin_service_portal_path, params: { information: "**Support hours**" }

    expect(response).to redirect_to(itsm_admin_service_portal_path)

    get itsm_service_portal_path

    expect(response.body).to include("<strong>Support hours</strong>")
  end

  it "lets an admin configure the project, type and options for a request form" do
    login_as(admin)

    get new_itsm_admin_request_form_path
    expect(response).to have_http_status(:ok)

    expect do
      post itsm_admin_request_forms_path,
           params: { request_form: { name: "Report a defect", project_id: project.id, type_id: type.id,
                                     ask_for_location: "1", allow_attachments: "0" } }
    end.to change(ITSM::RequestForm, :count).by(1)

    expect(response).to redirect_to(itsm_admin_service_portal_path)
    expect(ITSM::RequestForm.last).to have_attributes(project:, type:, ask_for_location: true, allow_attachments: false)
  end

  it "rejects a project and type combination that cannot create work packages" do
    login_as(admin)

    expect do
      post itsm_admin_request_forms_path,
           params: { request_form: { name: "Report a defect", project_id: project.id, type_id: create(:type).id } }
    end.not_to change(ITSM::RequestForm, :count)

    expect(response).to have_http_status(:unprocessable_content)
  end

  it "restricts portal configuration to admins" do
    login_as(user)

    expect do
      patch itsm_admin_service_portal_path, params: { information: "Forbidden change" }
    end.not_to change(Setting, :service_portal_information)

    expect(response).to have_http_status(:forbidden)
  end

  it "reviews a request and creates a work package as the requester in the configured project" do
    login_as(user)

    expect do
      post itsm_review_service_request_path(request_form), params: { service_request: attributes }
    end.not_to change(WorkPackage, :count)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Review request", "Damaged door")

    expect do
      post itsm_create_service_request_path(request_form),
           params: { service_request: attributes.merge(project_id: create(:project).id) }
    end.to change(WorkPackage, :count).by(1)

    work_package = project.work_packages.last
    expect(work_package).to have_attributes(subject: "Damaged door", author: user, type:)
    expect(work_package.description).to include("The hinge is loose.", "Second floor")
    receipt = ITSM::PortalRequest.find_by!(work_package:)
    expect(response).to redirect_to(itsm_service_request_receipt_path(receipt.receipt_token))

    follow_redirect!
    expect(response.body).to include("Damaged door")
    expect(response.body).not_to include("Second floor")

    type.default_variant.update!(itsm_portal_configuration: { enabled: true, show_location: true })
    get itsm_service_request_receipt_path(receipt.receipt_token)
    expect(response.body).to include("Second floor")

    login_as(create(:user))
    get itsm_service_request_receipt_path(receipt.receipt_token)
    expect(response).to have_http_status(:not_found)
  end

  it "lets an admin configure the two field choices independently" do
    login_as(admin)

    get edit_type_service_management_path(type_id: type.id)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Service Management", "In the creation form", "Visible to requester after creation")
    expect(response.body).not_to include("Saved preview")

    post toggle_type_service_management_path(type_id: type.id), params: { value: "0" }
    expect(response).to have_http_status(:no_content)

    patch type_service_management_path(type_id: type.id),
          params: { portal_configuration: { enabled: "1", collect_description: "1", show_description: "0" } }

    expect(response).to redirect_to(edit_type_service_management_path(type_id: type.id))
    configuration = ITSM::PortalConfiguration.for(type.default_variant.reload)
    expect(configuration.enabled?).to be(false)
    expect(configuration.collects?("description")).to be(true)
    expect(configuration.visible?("description")).to be(false)
  end

  it "allows a named variant to override its inherited requester visibility" do
    login_as(admin)
    type.default_variant.update!(itsm_portal_configuration: { enabled: true, show_description: true })
    variant = create(:type_variant, type:)
    expect(ITSM::PortalConfiguration.for(variant).visible?("description")).to be(true)

    patch type_variant_service_management_path(type_id: type.id, variant_id: variant.id),
          params: { portal_configuration: { enabled: "1", inherit_settings: "0", show_description: "0" } }

    expect(response).to have_http_status(:see_other)
    expect(ITSM::PortalConfiguration.for(variant.reload).visible?("description")).to be(false)
    expect(ITSM::PortalConfiguration.for(type.default_variant).visible?("description")).to be(true)
  end

  context "with a project-specific variant" do
    let(:variant) { create(:project_owned_type_variant, type:, project:) }
    let(:manager) do
      create(:user, member_with_permissions: { project => %i[manage_project_variants add_work_packages] })
    end
    let(:route) { { project_id: project, type_id: type.id, variant_id: variant.id } }

    before { project.project_types.find_by!(type:).update!(variant:) }

    it "copies portal settings from the variant currently used in the project" do
      type.update!(allow_project_variants: true)
      variant.update!(itsm_portal_configuration: { enabled: true, show_description: true })

      result = WorkPackageTypes::CreateVariantService.new(user: manager, type:)
                                                    .call(project:, variant_name: "Local support")

      expect(result).to be_success
      expect(result.result.reload.itsm_portal_configuration).to eq(variant.itsm_portal_configuration)
    end

    it "applies its own field settings to requests in its project" do
      login_as(manager)
      patch project_type_variant_service_management_path(**route),
            params: { portal_configuration: { inherit_settings: "0", collect_location: "0", show_description: "1" } }

      expect(response).to redirect_to(edit_project_type_variant_service_management_path(**route))
      expect(ITSM::PortalConfiguration.for(type.default_variant).collects?("location")).to be(true)

      login_as(user)
      post itsm_create_service_request_path(request_form), params: { service_request: attributes }
      follow_redirect!

      expect(response.body).to include("The hinge is loose.")
      expect(project.work_packages.last.description).not_to include("Second floor")
    end

    it "can disable its own portal entry without disabling the base type" do
      login_as(manager)
      patch project_type_variant_service_management_path(**route),
            params: { portal_configuration: { inherit_settings: "0" } }
      post toggle_project_type_variant_service_management_path(**route), params: { value: "0" }

      expect(response).to have_http_status(:no_content)
      expect(ITSM::PortalConfiguration.for(type.default_variant)).to be_enabled

      login_as(user)
      get itsm_new_service_request_path(request_form)
      expect(response).to have_http_status(:not_found)
    end
  end

  it "hides private request forms and rejects direct submissions without project permission" do
    login_as(create(:user))
    request_form

    get itsm_service_portal_path
    expect(response.body).not_to include(request_form.name)

    expect do
      post itsm_create_service_request_path(request_form), params: { service_request: attributes }
    end.not_to change(WorkPackage, :count)

    expect(response).to have_http_status(:not_found)
  end

  it "hides configured forms and rejects direct requests after the Help desk module is disabled" do
    login_as(user)
    request_form

    get itsm_service_portal_path
    expect(response.body).to include(request_form.name)

    project.enabled_modules.find_by!(name: "helpdesk").destroy!

    get itsm_service_portal_path
    expect(response.body).not_to include(request_form.name)

    get itsm_new_service_request_path(request_form)
    expect(response).to have_http_status(:not_found)

    post itsm_review_service_request_path(request_form), params: { service_request: attributes }
    expect(response).to have_http_status(:not_found)

    expect do
      post itsm_create_service_request_path(request_form), params: { service_request: attributes }
    end.not_to change(WorkPackage, :count)
    expect(response).to have_http_status(:not_found)
  end
end
