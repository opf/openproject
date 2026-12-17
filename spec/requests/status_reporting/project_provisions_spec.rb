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

RSpec.describe "Project status reporting settings", :skip_csrf, type: :rails_request do
  let(:project) { create(:project, identifier: "DELIVERY", enabled_module_names: %w[work_package_tracking status_reporting]) }
  let!(:connection) do
    StatusReporting::Connection.create!(
      name: "Receiving instance",
      url: "https://target.example.com",
      client_id: "source-application",
      client_secret: "source-secret"
    )
  end

  context "with a project editor" do
    current_user { create(:user, member_with_permissions: { project => %i[view_project edit_project] }) }

    it "offers the account connection in the project settings" do
      get project_settings_general_path(project)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Connect account for Receiving instance")
    end

    it "sends the project configuration and returns to project settings" do
      remote = instance_double(StatusReporting::RemoteClient)
      allow(StatusReporting::RemoteClient).to receive(:new).with(connection:, user: current_user).and_return(remote)
      receipt = ServiceResult.success(result: { "identifier" => project.identifier })
      allow(remote).to receive(:provision_project).and_return(receipt)

      post provision_status_reporting_project_path(project_id: project), params: { connection_id: connection.id }

      expect(response).to redirect_to(project_settings_general_path(project))
      expect(flash[:notice]).to eq("The project is ready for status reporting on Receiving instance.")
      expect(remote).to have_received(:provision_project).with(
        hash_including(
          format: "openproject-project-configuration",
          project: hash_including(identifier: project.identifier)
        )
      )
    end

    it "hides provisioning and explains the missing module on direct access", :aggregate_failures do
      project.enabled_module_names = %w[work_package_tracking]
      get project_settings_general_path(project)

      expect(response.body).not_to include("Connect account for Receiving instance")

      post provision_status_reporting_project_path(project_id: project), params: { connection_id: connection.id }

      expect(response).to redirect_to(project_settings_general_path(project))
      expect(flash[:alert]).to include("Enable Status Reporting")
    end
  end

  context "without project edit permission" do
    current_user { create(:user, member_with_permissions: { project => [:view_work_packages] }) }

    it "rejects a provisioning request" do
      post provision_status_reporting_project_path(project_id: project), params: { connection_id: connection.id }

      expect(response).to have_http_status(:forbidden)
    end
  end
end
