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

RSpec.describe "GET /projects/:project_id/members/new", type: :rails_request do
  shared_let(:project) { create(:project) }
  shared_let(:manager_role) { create(:project_role, name: "Manager", permissions: %i[view_members manage_members]) }
  shared_let(:reader_role) { create(:project_role, name: "Reader", permissions: %i[view_members]) }

  let(:preview_link_selector) { "op-members--role-preview-link" }

  before do
    login_as current
    get new_project_member_path(project), as: :turbo_stream
  end

  context "when the user may manage members" do
    let(:current) { create(:user, member_with_roles: { project => [manager_role] }) }

    it "opens the add members dialog with the role permissions preview" do
      expect(response).to have_http_status(:ok)
      expect(response).to have_turbo_stream(action: "dialog", target: Members::AddDialogComponent.wrapper_key)
      expect(response.body).to include(preview_link_selector)
      expect(response.body).to include(role_permissions_dialog_path(manager_role), role_permissions_dialog_path(reader_role))
    end
  end

  context "when the user may only view members" do
    let(:current) { create(:user, member_with_roles: { project => [reader_role] }) }

    it "is forbidden and does not expose the role permissions preview" do
      expect(response).to have_http_status(:forbidden)
      expect(response.body).not_to include(preview_link_selector)
    end
  end
end
