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

RSpec.describe "Members delete dialogs", type: :rails_request do
  shared_let(:project) { create(:project) }
  shared_let(:manager_role) do
    create(:project_role, name: "Manager", permissions: %i[view_members manage_members share_work_packages])
  end
  shared_let(:reader_role) { create(:project_role, name: "Reader", permissions: %i[view_members]) }
  shared_let(:other_user) { create(:user, member_with_roles: { project => [reader_role] }) }
  shared_let(:shared_work_package) { create(:work_package, project:) }
  shared_let(:work_package_share) do
    create(:work_package_member, entity: shared_work_package, principal: other_user, roles: [create(:view_work_package_role)])
  end

  before { login_as current }

  describe "GET /projects/:project_id/members/by_principal/:principal_id/delete_dialog" do
    subject(:request) { get delete_dialog_project_members_path(project, other_user), as: :turbo_stream }

    context "when the user may manage members" do
      let(:current) { create(:user, member_with_roles: { project => [manager_role] }) }

      it "opens the remove member dialog" do
        request

        expect(response).to have_http_status(:ok)
        expect(response).to have_turbo_stream(action: "dialog")
        expect(response.body).to include("principal-#{other_user.id}-delete-member-dialog")
        expect(response.body).to include("/projects/#{project.identifier}/members/by_principal/#{other_user.id}?project=true")
        expect(response.body).to include("Remove member and shares")
      end
    end

    context "when the user may only view members" do
      let(:current) { create(:user, member_with_roles: { project => [reader_role] }) }

      it "is forbidden" do
        request

        expect(response).to have_http_status(:forbidden)
      end
    end

    context "when the principal is no project member" do
      let(:current) { create(:user, member_with_roles: { project => [manager_role] }) }

      it "is not found" do
        get delete_dialog_project_members_path(project, create(:user)), as: :turbo_stream

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "GET /projects/:project_id/members/by_principal/:principal_id/delete_shares_dialog" do
    subject(:request) { get delete_shares_dialog_project_members_path(project, other_user), as: :turbo_stream }

    context "when the user may share work packages" do
      let(:current) { create(:user, member_with_roles: { project => [manager_role] }) }

      it "opens the revoke shares dialog" do
        request

        expect(response).to have_http_status(:ok)
        expect(response).to have_turbo_stream(action: "dialog")
        expect(response.body).to include("principal-#{other_user.id}-delete-work-package-shares-dialog")
        expect(response.body).to include("has been shared with this user.")
        expect(response.body).to include("Revoke access")
        expect(response.body)
          .to include("/projects/#{project.identifier}/members/by_principal/#{other_user.id}?work_package_shares_role_id=all")
      end
    end

    context "when the user may only view members" do
      let(:current) { create(:user, member_with_roles: { project => [reader_role] }) }

      it "is forbidden" do
        request

        expect(response).to have_http_status(:forbidden)
      end
    end
  end
end
