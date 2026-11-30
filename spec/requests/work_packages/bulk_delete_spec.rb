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

RSpec.describe "Bulk deleting work packages", :skip_csrf, type: :rails_request do
  shared_let(:project) { create(:project) }
  shared_let(:user) do
    create(:user, member_with_permissions: { project => %i[view_work_packages delete_work_packages
                                                           view_time_entries edit_time_entries] })
  end
  shared_let(:parent) { create(:work_package, project:) }
  shared_let(:child) { create(:work_package, project:, parent:) }
  shared_let(:grandchild) { create(:work_package, project:, parent: child) }
  shared_let(:other) { create(:work_package, project:) }

  before { login_as user }

  context "when a child has logged time" do
    let!(:time_entry) { create(:time_entry, user:, entity: child) }

    it "asks what to do with the time entries" do
      delete "/work_packages/bulk", params: { ids: [parent.id] }

      expect(response).to redirect_to(reassign_work_packages_bulk_path(ids: [parent.id], delete_descendants: true))
      expect(WorkPackage.where(id: [parent.id, child.id]).count).to eq(2)
      expect(TimeEntry).to exist(time_entry.id)
    end

    it "lists time entries on the reassign screen" do
      get "/work_packages/bulk/reassign", params: { ids: [parent.id] }

      expect(page).to have_css("li", text: "Time entry")
    end

    it "keeps them when only the parent is deleted" do
      delete "/work_packages/bulk", params: { ids: [parent.id], delete_descendants: false }

      expect(WorkPackage).not_to exist(parent.id)
      expect(child.reload.parent_id).to be_nil
      expect(time_entry.reload.entity).to eq(child)
    end

    it "moves them to the chosen work package" do
      delete "/work_packages/bulk",
             params: { ids: [parent.id], to_do: { action: "reassign", reassign_to_id: other.id } }

      expect(WorkPackage.where(id: [parent.id, child.id])).to be_empty
      expect(time_entry.reload.entity).to eq(other)
    end

    it "refuses to move them to that child" do
      delete "/work_packages/bulk",
             params: { ids: [parent.id], to_do: { action: "reassign", reassign_to_id: child.id } }

      expect(response).to redirect_to(reassign_work_packages_bulk_path(ids: [parent.id], delete_descendants: true))
      expect(WorkPackage.where(id: [parent.id, child.id]).count).to eq(2)
      expect(time_entry.reload.entity).to eq(child)
    end

    it "leaves the work packages being deleted out of the reassign picker" do
      get "/work_packages/bulk/reassign", params: { ids: [parent.id] }

      autocompleter = page.find("opce-autocompleter[data-input-name='\"to_do[reassign_to_id]\"']", visible: :all)
      expect(JSON.parse(autocompleter["data-filters"]))
        .to include({ "name" => "id", "operator" => "!", "values" => [parent, child, grandchild].map { it.id.to_s } })
    end
  end

  context "when several selected work packages have logged time" do
    let!(:time_entry) { create(:time_entry, user:, entity: parent) }

    it "refuses to move them to another selected work package" do
      delete "/work_packages/bulk",
             params: { ids: [parent.id, other.id], to_do: { action: "reassign", reassign_to_id: other.id } }

      expect(WorkPackage.where(id: [parent.id, other.id]).count).to eq(2)
      expect(time_entry.reload.entity).to eq(parent)
    end
  end

  context "when a grandchild has logged time" do
    let!(:time_entry) { create(:time_entry, user:, entity: grandchild) }

    it "asks what to do with the time entries" do
      delete "/work_packages/bulk", params: { ids: [parent.id] }

      expect(response).to redirect_to(reassign_work_packages_bulk_path(ids: [parent.id], delete_descendants: true))
      expect(TimeEntry).to exist(time_entry.id)
    end
  end

  context "when a child the user cannot see has logged time" do
    shared_let(:foreign_project) { create(:project) }
    shared_let(:foreign_child) { create(:work_package, project: foreign_project, parent:) }
    let!(:time_entry) { create(:time_entry, entity: foreign_child) }

    it "deletes the parent without asking and leaves the child's time entries alone" do
      delete "/work_packages/bulk", params: { ids: [parent.id] }

      expect(response).not_to redirect_to(reassign_work_packages_bulk_path(ids: [parent.id], delete_descendants: true))
      expect(WorkPackage).not_to exist(parent.id)
      expect(foreign_child.reload.parent_id).to be_nil
      expect(time_entry.reload.entity).to eq(foreign_child)
    end
  end

  context "when the delete contract refuses a child that has logged time" do
    let!(:time_entry) { create(:time_entry, user:, entity: child) }

    before do
      refusing = instance_double(WorkPackages::DeleteContract, validate: false, errors: ActiveModel::Errors.new(child))
      allow(WorkPackages::DeleteContract).to receive(:new).and_call_original
      allow(WorkPackages::DeleteContract).to receive(:new).with(child, any_args).and_return(refusing)
    end

    it "deletes the parent without asking and leaves the child's time entries alone" do
      delete "/work_packages/bulk", params: { ids: [parent.id] }

      expect(response).not_to redirect_to(reassign_work_packages_bulk_path(ids: [parent.id], delete_descendants: true))
      expect(WorkPackage).not_to exist(parent.id)
      expect(child.reload.parent_id).to be_nil
      expect(time_entry.reload.entity).to eq(child)
    end
  end
end
