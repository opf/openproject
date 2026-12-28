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
  shared_let(:invisible) { create(:work_package) }

  # What Turbo sends with a form submission, so both Turbo stream and HTML responses are accepted.
  let(:turbo_headers) { { "Accept" => "text/vnd.turbo-stream.html, text/html, application/xhtml+xml" } }
  let(:reassign_path) { reassign_work_packages_bulk_path(ids: [parent.id], delete_descendants: true) }

  before { login_as user }

  describe "the delete dialog" do
    subject(:request) { get "/work_packages/bulk/delete_dialog", params:, headers: turbo_headers }

    let(:params) { { ids: [parent.id] } }

    it "offers to delete just the selection when it has descendants" do
      request

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('name="delete_descendants"')
      expect(response.body).to include("Delete just this work package")
    end

    context "for a work package the user cannot see" do
      let(:params) { { ids: [invisible.id] } }

      it "denies access" do
        request

        expect(response).to have_http_status(:forbidden)
      end
    end

    context "for visible and invisible work packages" do
      let(:params) { { ids: [other.id, invisible.id] } }

      it "denies access instead of offering to delete the visible subset" do
        request

        expect(response).to have_http_status(:forbidden)
      end
    end
  end

  describe "confirming the deletion" do
    subject(:request) { post "/work_packages/bulk/confirm_delete", params:, headers: turbo_headers }

    let(:params) { { ids: [parent.id], delete_descendants: true } }

    it "opens the confirmation dialog without deleting anything" do
      request

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(WorkPackages::DeleteDescendantsDialogComponent::DIALOG_ID)
      expect(WorkPackage).to exist(parent.id)
      expect(child.reload.parent_id).to eq(parent.id)
    end

    context "when keeping the descendants" do
      let(:params) { super().merge(delete_descendants: false) }

      it "deletes only the selection and detaches the descendants" do
        request

        expect(WorkPackage).not_to exist(parent.id)
        expect(child.reload.parent_id).to be_nil
      end
    end

    context "when the user may see but not delete the work packages" do
      shared_let(:view_only_project) { create(:project) }
      shared_let(:undeletable) { create(:work_package, project: view_only_project) }

      let(:params) { super().merge(ids: [undeletable.id]) }

      before do
        create(:member, project: view_only_project, principal: user,
                        roles: [create(:project_role, permissions: %i[view_work_packages])])
      end

      it "denies access" do
        request

        expect(response).to have_http_status(:forbidden)
        expect(WorkPackage).to exist(undeletable.id)
      end
    end
  end

  describe "deleting" do
    subject(:request) { delete "/work_packages/bulk", params: }

    let(:params) { { ids: [parent.id] } }

    it "deletes the selection with its descendants and redirects to the project" do
      ids = [parent, child, grandchild].map(&:id)

      request

      expect(WorkPackage.where(id: ids)).to be_empty
      expect(response).to redirect_to(project_work_packages_path(project))
    end

    it "counts the descendants it deleted along the way" do
      request

      expect(flash[:notice]).to eq("Successfully deleted 3 work packages.")
    end

    context "with several work packages selected" do
      let(:params) { { ids: [parent.id, other.id] } }

      it "deletes all of them with their descendants" do
        ids = [parent, child, grandchild, other].map(&:id)

        request

        expect(WorkPackage.where(id: ids)).to be_empty
      end
    end

    context "with an ancestor that is only rescheduled" do
      shared_let(:scheduled_parent) { create(:work_package, project:, schedule_manually: false) }
      shared_let(:early_child) do
        create(:work_package, project:, parent: scheduled_parent,
                              start_date: Date.parse("2026-01-05"), due_date: Date.parse("2026-01-09"))
      end
      shared_let(:late_child) do
        create(:work_package, project:, parent: scheduled_parent,
                              start_date: Date.parse("2026-02-02"), due_date: Date.parse("2026-02-06"))
      end

      let(:params) { { ids: [early_child.id] } }

      it "does not count the ancestor as deleted" do
        request

        expect(flash[:notice]).to eq("Successfully deleted 1 work package.")
      end
    end

    context "with a parent, its child and their successor" do
      shared_let(:scheduled_parent) { create(:work_package, project:, schedule_manually: false) }
      shared_let(:scheduled_child) { create(:work_package, project:, parent: scheduled_parent) }
      shared_let(:successor) { create(:work_package, project:) }

      let(:ids) { [scheduled_parent.id, scheduled_child.id, successor.id] }
      let(:params) { { ids: } }

      before { create(:follows_relation, predecessor: scheduled_parent, successor:) }

      it "deletes them all without errors" do
        request

        expect(WorkPackage.where(id: ids)).to be_empty
        expect(flash[:error]).to be_nil
      end
    end

    context "with children following each other" do
      shared_let(:scheduled_parent) { create(:work_package, project:, schedule_manually: false) }
      shared_let(:predecessor) { create(:work_package, project:, parent: scheduled_parent, schedule_manually: true) }
      shared_let(:successor) { create(:work_package, project:, parent: scheduled_parent, schedule_manually: false) }

      let(:ids) { [scheduled_parent.id, predecessor.id, successor.id] }
      let(:params) { { ids: } }

      before { create(:follows_relation, predecessor:, successor:) }

      it "deletes them all without errors" do
        request

        expect(WorkPackage.where(id: ids)).to be_empty
        expect(flash[:error]).to be_nil
      end
    end

    context "when a child has logged time" do
      let!(:time_entry) { create(:time_entry, user:, entity: child) }

      it "asks what to do with the time entries" do
        request

        expect(response).to redirect_to(reassign_path)
        expect(WorkPackage.where(id: [parent.id, child.id]).count).to eq(2)
        expect(TimeEntry).to exist(time_entry.id)
      end

      context "when keeping the children" do
        let(:params) { super().merge(delete_descendants: false) }

        it "keeps the child's time entries" do
          request

          expect(WorkPackage).not_to exist(parent.id)
          expect(child.reload.parent_id).to be_nil
          expect(time_entry.reload.entity).to eq(child)
        end
      end

      context "when moving the time entries to another work package" do
        let(:params) { super().merge(to_do: { action: "reassign", reassign_to_id: other.id }) }

        it "moves them there" do
          request

          expect(WorkPackage.where(id: [parent.id, child.id])).to be_empty
          expect(time_entry.reload.entity).to eq(other)
        end
      end

      context "when moving the time entries to that child" do
        let(:params) { super().merge(to_do: { action: "reassign", reassign_to_id: child.id }) }

        it "refuses" do
          request

          expect(response).to redirect_to(reassign_path)
          expect(WorkPackage.where(id: [parent.id, child.id]).count).to eq(2)
          expect(time_entry.reload.entity).to eq(child)
        end
      end
    end

    context "when a grandchild has logged time" do
      let!(:time_entry) { create(:time_entry, user:, entity: grandchild) }

      it "asks what to do with the time entries" do
        request

        expect(response).to redirect_to(reassign_path)
        expect(TimeEntry).to exist(time_entry.id)
      end
    end

    context "when the parent has logged time" do
      let!(:time_entry) { create(:time_entry, user:, entity: parent) }

      context "when moving the time entries to another selected work package" do
        let(:params) { { ids: [parent.id, other.id], to_do: { action: "reassign", reassign_to_id: other.id } } }

        it "refuses" do
          request

          expect(WorkPackage.where(id: [parent.id, other.id]).count).to eq(2)
          expect(time_entry.reload.entity).to eq(parent)
        end
      end

      context "when keeping the children" do
        let(:params) { super().merge(delete_descendants: false) }

        it "carries the choice to the reassign screen" do
          request

          expect(response).to redirect_to(reassign_work_packages_bulk_path(ids: [parent.id], delete_descendants: false))
        end

        context "when a child has logged time too" do
          let!(:child_time_entry) { create(:time_entry, user:, entity: child) }

          context "when deleting the time entries" do
            let(:params) { super().merge(to_do: { action: "destroy" }) }

            it "deletes only the parent's" do
              request

              expect(TimeEntry).not_to exist(time_entry.id)
              expect(child_time_entry.reload.entity).to eq(child)
            end
          end

          context "when moving the time entries to that child" do
            let(:params) { super().merge(to_do: { action: "reassign", reassign_to_id: child.id }) }

            it "moves the parent's there" do
              request

              expect(WorkPackage).not_to exist(parent.id)
              expect(time_entry.reload.entity).to eq(child)
              expect(child_time_entry.reload.entity).to eq(child)
            end
          end
        end
      end
    end

    context "when a child the user cannot see has logged time" do
      shared_let(:foreign_child) { create(:work_package, project: invisible.project, parent:) }
      let!(:time_entry) { create(:time_entry, entity: foreign_child) }

      it "deletes the parent without asking and leaves the child's time entries alone" do
        request

        expect(response).not_to redirect_to(reassign_path)
        expect(WorkPackage).not_to exist(parent.id)
        expect(foreign_child.reload.parent_id).to be_nil
        expect(time_entry.reload.entity).to eq(foreign_child)
        expect(flash[:error]).to be_nil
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
        request

        expect(response).not_to redirect_to(reassign_path)
        expect(WorkPackage).not_to exist(parent.id)
        expect(child.reload.parent_id).to be_nil
        expect(time_entry.reload.entity).to eq(child)
      end
    end
  end

  describe "the reassign screen" do
    subject(:request) { get "/work_packages/bulk/reassign", params: }

    let(:params) { { ids: [parent.id] } }
    let!(:time_entry) { create(:time_entry, user:, entity: child) }

    it "lists a child's time entries" do
      request

      expect(page).to have_css("li", text: "Time entry")
    end

    it "leaves the work packages being deleted out of the picker" do
      request

      autocompleter = page.find("opce-autocompleter[data-input-name='\"to_do[reassign_to_id]\"']", visible: :all)
      expect(JSON.parse(autocompleter["data-filters"]))
        .to include({ "name" => "id", "operator" => "!", "values" => [parent, child, grandchild].map { it.id.to_s } })
    end

    context "when keeping the children" do
      let(:params) { super().merge(delete_descendants: false) }
      let!(:time_entry) { create(:time_entry, user:, entity: parent) }

      it "keeps the choice in the form" do
        request

        expect(page).to have_css("input[name='delete_descendants'][value='false']", visible: :all)
      end
    end
  end
end
