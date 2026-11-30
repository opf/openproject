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
  subject(:request) { delete "/work_packages/bulk", params: }

  shared_let(:project) { create(:project) }
  shared_let(:user) do
    create(:user, member_with_permissions: { project => %i[view_work_packages delete_work_packages
                                                           view_cost_entries edit_cost_entries] })
  end
  shared_let(:parent) { create(:work_package, project:) }
  shared_let(:child) { create(:work_package, project:, parent:) }
  shared_let(:other) { create(:work_package, project:) }

  let(:params) { { ids: [parent.id] } }
  let(:reassign_path) { reassign_work_packages_bulk_path(ids: [parent.id], delete_descendants: true) }
  let!(:cost_entry) { create(:cost_entry, user:, entity: child) }

  before { login_as user }

  it "asks what to do with a child's cost entries" do
    request

    expect(response).to redirect_to(reassign_path)
    expect(WorkPackage.where(id: [parent.id, child.id]).count).to eq(2)
    expect(CostEntry).to exist(cost_entry.id)
  end

  context "when moving the cost entries to another work package" do
    let(:params) { super().merge(to_do: { action: "reassign", reassign_to_id: other.id }) }

    it "moves them there" do
      request

      expect(WorkPackage.where(id: [parent.id, child.id])).to be_empty
      expect(cost_entry.reload.entity).to eq(other)
    end
  end

  context "when moving the cost entries to that child" do
    let(:params) { super().merge(to_do: { action: "reassign", reassign_to_id: child.id }) }

    it "refuses" do
      request

      expect(response).to redirect_to(reassign_path)
      expect(WorkPackage.where(id: [parent.id, child.id]).count).to eq(2)
      expect(cost_entry.reload.entity).to eq(child)
    end
  end

  context "when the target accepts the time entries but not the cost entries" do
    shared_let(:time_only_project) { create(:project) }
    shared_let(:time_only_target) { create(:work_package, project: time_only_project) }

    let(:params) { super().merge(to_do: { action: "reassign", reassign_to_id: time_only_target.id }) }
    let!(:time_entry) { create(:time_entry, user:, entity: child) }

    before do
      create(:member, project: time_only_project, principal: user,
                      roles: [create(:project_role, permissions: %i[view_work_packages edit_time_entries])])
    end

    it "moves neither" do
      request

      expect(WorkPackage.where(id: [parent.id, child.id]).count).to eq(2)
      expect(time_entry.reload.entity).to eq(child)
      expect(cost_entry.reload.entity).to eq(child)
    end
  end
end
