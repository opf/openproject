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

RSpec.describe "Bulk deleting work packages with cost entries", :skip_csrf, type: :rails_request do
  shared_let(:project) { create(:project) }
  shared_let(:user) do
    create(:user, member_with_permissions: { project => %i[view_work_packages delete_work_packages
                                                           view_cost_entries edit_cost_entries] })
  end
  shared_let(:parent) { create(:work_package, project:) }
  shared_let(:child) { create(:work_package, project:, parent:) }
  shared_let(:other) { create(:work_package, project:) }

  let!(:cost_entry) { create(:cost_entry, user:, entity: child) }

  before { login_as user }

  it "asks what to do with a child's cost entries" do
    delete "/work_packages/bulk", params: { ids: [parent.id] }

    expect(response).to redirect_to(reassign_work_packages_bulk_path(ids: [parent.id], delete_descendants: true))
    expect(WorkPackage.where(id: [parent.id, child.id]).count).to eq(2)
    expect(CostEntry).to exist(cost_entry.id)
  end

  it "moves a child's cost entries to the chosen work package" do
    delete "/work_packages/bulk",
           params: { ids: [parent.id], to_do: { action: "reassign", reassign_to_id: other.id } }

    expect(WorkPackage.where(id: [parent.id, child.id])).to be_empty
    expect(cost_entry.reload.entity).to eq(other)
  end

  it "refuses to move a child's cost entries to that child" do
    delete "/work_packages/bulk",
           params: { ids: [parent.id], to_do: { action: "reassign", reassign_to_id: child.id } }

    expect(response).to redirect_to(reassign_work_packages_bulk_path(ids: [parent.id], delete_descendants: true))
    expect(WorkPackage.where(id: [parent.id, child.id]).count).to eq(2)
    expect(cost_entry.reload.entity).to eq(child)
  end

  context "when the target accepts the time entries but not the cost entries" do
    shared_let(:time_only_project) { create(:project) }
    shared_let(:time_only_target) { create(:work_package, project: time_only_project) }

    let!(:time_entry) { create(:time_entry, user:, entity: child) }

    before do
      create(:member, project: time_only_project, principal: user,
                      roles: [create(:project_role, permissions: %i[view_work_packages edit_time_entries])])
    end

    it "moves neither" do
      delete "/work_packages/bulk",
             params: { ids: [parent.id], to_do: { action: "reassign", reassign_to_id: time_only_target.id } }

      expect(WorkPackage.where(id: [parent.id, child.id]).count).to eq(2)
      expect(time_entry.reload.entity).to eq(child)
      expect(cost_entry.reload.entity).to eq(child)
    end
  end
end
