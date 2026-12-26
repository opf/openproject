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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe Planner::SyncWorkspaceStatusService do
  let!(:task_type) { create(:type_task) }
  let!(:role) { create(:project_role, permissions: ProjectRole::PERMISSIONS_FOR_PROJECT_CREATOR) }
  let(:user) { create(:user) }
  let!(:workspace) { Planner::ProjectService.new(user).call.result }

  it "archives the workspace when its user is locked and restores it once they are active again" do
    user.locked!
    expect(workspace.reload).to be_archived

    user.active!
    expect(workspace.reload).to be_active
    expect(Planner::ProjectService.new(User.find(user.id)).call.result).to eq(workspace)
  end

  it "follows changes made through the user administration" do
    admin = create(:admin)

    Users::UpdateService.new(user: admin, model: user).call(status: "locked")
    expect(workspace.reload).to be_archived
  end

  it "leaves the user's other projects active" do
    project = create(:project, members: { user => role })
    user.locked!

    expect(project.reload).to be_active
  end

  it "does nothing for users without a workspace" do
    expect { create(:user).locked! }.not_to raise_error
  end

  it "follows the LDAP synchronization", with_config: { ldap_users_sync_status: true } do
    ldap = Ldap::BaseService.new(build_stubbed(:ldap_auth_source))

    ldap.send(:lock_user!, user)
    expect(workspace.reload).to be_archived

    ldap.send(:activate_user!, user)
    expect(workspace.reload).to be_active
  end
end
