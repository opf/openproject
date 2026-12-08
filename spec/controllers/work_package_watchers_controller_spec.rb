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

RSpec.describe WorkPackageWatchersController do
  shared_let(:user) { create(:admin) }
  shared_let(:project) { create(:project) }
  shared_let(:work_package) { create(:work_package, project:) }
  shared_let(:watchable_user) { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }
  shared_let(:other_watchable_user) { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }

  current_user { user }

  describe "GET /work_packages/:work_package_id/watchers/new" do
    before do
      allow(WorkPackageWatchersTab::AddWatcherDialogComponent).to receive(:new).and_call_original
      allow(controller).to receive(:respond_with_dialog).and_call_original
    end

    it "renders the add watcher dialog" do
      get("new", params: { work_package_id: work_package.id }, as: :turbo_stream)

      expect(response).to be_successful
      expect(WorkPackageWatchersTab::AddWatcherDialogComponent).to have_received(:new)
        .with(work_package:)
      expect(controller).to have_received(:respond_with_dialog)
    end

    context "without add_work_package_watchers permission" do
      current_user { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }

      it "is forbidden" do
        get("new", params: { work_package_id: work_package.id }, as: :turbo_stream)

        expect(response).to have_http_status(:forbidden)
        expect(WorkPackageWatchersTab::AddWatcherDialogComponent).not_to have_received(:new)
      end
    end
  end

  describe "POST /work_packages/:work_package_id/watchers" do
    before do
      allow(WorkPackageWatchersTab::IndexComponent).to receive(:new).and_call_original
      allow(controller).to receive(:replace_via_turbo_stream).and_call_original
    end

    it "adds the user as a watcher" do
      post("create",
           params: { work_package_id: work_package.id, user_ids: [watchable_user.id] },
           as: :turbo_stream)

      expect(response).to be_successful
      expect(work_package.reload.watcher_users).to contain_exactly(watchable_user)

      expect(WorkPackageWatchersTab::IndexComponent).to have_received(:new)
        .with(work_package:)
      expect(controller).to have_received(:replace_via_turbo_stream)
        .with(component: an_instance_of(WorkPackageWatchersTab::IndexComponent))
    end

    it "adds multiple users as watchers in one submission" do
      post("create",
           params: { work_package_id: work_package.id, user_ids: [watchable_user.id, other_watchable_user.id] },
           as: :turbo_stream)

      expect(response).to be_successful
      expect(work_package.reload.watcher_users).to contain_exactly(watchable_user, other_watchable_user)
    end

    context "without add_work_package_watchers permission" do
      current_user { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }

      it "is forbidden and does not add the watcher" do
        post("create",
             params: { work_package_id: work_package.id, user_ids: [watchable_user.id] },
             as: :turbo_stream)

        expect(response).to have_http_status(:forbidden)
        expect(work_package.reload.watcher_users).to be_empty
      end
    end

    context "with an empty selection" do
      before do
        allow(WorkPackageWatchersTab::AddWatcherFormComponent).to receive(:new).and_call_original
        allow(controller).to receive(:update_via_turbo_stream).and_call_original
      end

      it "renders the form with errors and does not add a watcher" do
        post("create",
             params: { work_package_id: work_package.id, user_ids: [""] },
             as: :turbo_stream)

        expect(response).to have_http_status(:unprocessable_content)
        expect(work_package.reload.watcher_users).to be_empty

        expect(WorkPackageWatchersTab::AddWatcherFormComponent).to have_received(:new)
          .with(work_package:, errors: ["User can't be blank."])
        expect(controller).to have_received(:update_via_turbo_stream)
      end
    end

    context "with a user id the current user is not allowed to see" do
      shared_let(:unrelated_project) { create(:project) }
      shared_let(:invisible_user) { create(:user, member_with_permissions: { unrelated_project => %i[view_work_packages] }) }

      current_user { create(:user, member_with_permissions: { project => %i[view_work_packages add_work_package_watchers] }) }

      before do
        allow(WorkPackageWatchersTab::AddWatcherFormComponent).to receive(:new).and_call_original
        allow(controller).to receive(:update_via_turbo_stream).and_call_original
      end

      it "does not add the watcher and does not leak the invisible user's name in the error" do
        post("create",
             params: { work_package_id: work_package.id, user_ids: [invisible_user.id] },
             as: :turbo_stream)

        expect(response).to have_http_status(:unprocessable_content)
        expect(work_package.reload.watcher_users).to be_empty

        expect(WorkPackageWatchersTab::AddWatcherFormComponent).to have_received(:new)
          .with(work_package:, errors: ["User can't be blank."])
      end
    end

    context "with a mix of a valid and a not-allowed-to-watch user" do
      shared_let(:unrelated_user) { create(:user) }

      before do
        allow(WorkPackageWatchersTab::AddWatcherFormComponent).to receive(:new).and_call_original
        allow(controller).to receive(:update_via_turbo_stream).and_call_original
      end

      it "adds the valid watcher and reports the failure for the other one" do
        post("create",
             params: { work_package_id: work_package.id, user_ids: [watchable_user.id, unrelated_user.id] },
             as: :turbo_stream)

        expect(response).to have_http_status(:unprocessable_content)
        expect(work_package.reload.watcher_users).to contain_exactly(watchable_user)

        expect(WorkPackageWatchersTab::IndexComponent).to have_received(:new)
          .with(work_package:)
        expect(WorkPackageWatchersTab::AddWatcherFormComponent).to have_received(:new)
          .with(work_package:, errors: [a_string_including(unrelated_user.name)])
      end
    end
  end

  describe "DELETE /work_packages/:work_package_id/watchers/:id" do
    before do
      create(:watcher, watchable: work_package, user: watchable_user)
      allow(WorkPackageWatchersTab::IndexComponent).to receive(:new).and_call_original
      allow(controller).to receive(:replace_via_turbo_stream).and_call_original
    end

    it "removes the watcher" do
      delete("destroy", params: { work_package_id: work_package.id, id: watchable_user.id }, as: :turbo_stream)

      expect(response).to be_successful
      expect(work_package.reload.watcher_users).to be_empty

      expect(WorkPackageWatchersTab::IndexComponent).to have_received(:new)
        .with(work_package:)
      expect(controller).to have_received(:replace_via_turbo_stream)
        .with(component: an_instance_of(WorkPackageWatchersTab::IndexComponent))
    end

    it "does nothing if the given user is not a watcher" do
      other_user = create(:user)

      delete("destroy", params: { work_package_id: work_package.id, id: other_user.id }, as: :turbo_stream)

      expect(response).to be_successful
      expect(work_package.reload.watcher_users).to contain_exactly(watchable_user)
    end

    context "without delete_work_package_watchers permission" do
      current_user { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }

      it "is forbidden and does not remove the watcher" do
        delete("destroy", params: { work_package_id: work_package.id, id: watchable_user.id }, as: :turbo_stream)

        expect(response).to have_http_status(:forbidden)
        expect(work_package.reload.watcher_users).to contain_exactly(watchable_user)
      end
    end
  end
end
