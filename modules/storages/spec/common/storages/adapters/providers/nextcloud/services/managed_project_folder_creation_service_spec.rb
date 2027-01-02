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

module Storages
  module Adapters
    module Providers
      module Nextcloud
        module Services
          RSpec.describe ManagedProjectFolderCreationService, :disable_ssrf_filter, :webmock do
            include ManagedFolderHelper

            shared_let(:storage) { create(:nextcloud_storage_with_local_connection, :as_automatically_managed) }

            let(:project) { create(:project, name: "Undeath Star") }
            let(:managed_project_storage) { create(:project_storage, :as_automatically_managed, project:, storage:) }
            let(:unmanaged_project_storage) { create(:project_storage, storage:) }

            subject(:service) { described_class }

            before do
              Adapters::Registry.stub(
                "nextcloud.models.managed_folder_identifier",
                ManagedFolderIdentifierHelper::NextcloudTestIdentifier
              )
            end

            context "when the project storage is unmanaged" do
              it "returns a failure(simple_error)" do
                expect(service.call(unmanaged_project_storage)).to be_failure
              end

              it "has a code of :non_managed" do
                result = service.call(unmanaged_project_storage)

                expect(result.failure.code).to eq(:non_managed)
              end

              it "makes no requests" do
                expect { service.call(unmanaged_project_storage) }.not_to change { WebMock.executed_requests.size }
              end
            end

            context "when the project storage is managed" do
              context "when the project is archived" do
                let(:archived_project) { create(:project, active: false) }

                before { managed_project_storage.update!(project: archived_project) }

                it "returns a success" do
                  expect(service.call(managed_project_storage)).to be_success
                end

                it "has a code of :non_managed" do
                  result = service.call(managed_project_storage)

                  expect(result.value!).to eq(:project_archived)
                end

                it "makes no requests" do
                  expect { service.call(managed_project_storage) }.not_to change { WebMock.executed_requests.size }
                end
              end

              context "when the project has been renamed", vcr: "nextcloud/project_storage_create_folder_renamed" do
                before do
                  folder = create_folder(managed_project_storage.managed_project_folder_name, storage.group_folder)
                  managed_project_storage.update!(project_folder_id: folder.id)
                end

                it "renames the remote folder" do
                  project.update!(name: "Completely Harmless Moon")

                  # we need to re-instantiate as the managed identifier is cached
                  project_storage = ProjectStorage.find(managed_project_storage.id)
                  result = service.call(project_storage)
                  expect(result).to be_success

                  file = get_remote_file_info(project_storage.project_folder_id)
                  expect(file.name).to eq(project_storage.managed_project_folder_name)
                ensure
                  delete_remote_folder(project_storage.managed_project_folder_path.chop)
                end
              end

              context "when the project folder hasn't been created yet", vcr: "nextcloud/project_storage_create_folder" do
                it "creates a remote folder" do
                  result = service.call(managed_project_storage)
                  expect(result).to be_success

                  folder = result.value!

                  expect(folder).to be_a(Results::StorageFile)
                  expect(folder.name).to eq(managed_project_storage.managed_project_folder_name)
                  expect(managed_project_storage.reload.project_folder_id).to eq(folder.id)
                ensure
                  delete_remote_folder(managed_project_storage.managed_project_folder_path.chop)
                end

                it "keeps track of the last project folder id" do
                  expect { service.call(managed_project_storage) }.to change(LastProjectFolder, :count).by(1)
                ensure
                  delete_remote_folder(managed_project_storage.managed_project_folder_path.chop)
                end
              end

              context "when the project storage project folder id is duplicated" do
                before { create(:project_storage, storage:, project_folder_id: "-1") }

                it "returns a failure(simple_error)" do
                  managed_project_storage.update!(project_folder_id: "-1")
                  expect(service.call(managed_project_storage.reload)).to be_failure
                end

                it "has a code of :non_managed" do
                  managed_project_storage.update!(project_folder_id: "-1")

                  result = service.call(managed_project_storage.reload)

                  expect(result.failure.code).to eq(:folder_id_collision)
                end

                it "makes no requests" do
                  managed_project_storage.update!(project_folder_id: "-1")

                  expect { service.call(managed_project_storage.reload) }.not_to change { WebMock.executed_requests.size }
                end
              end
            end

            private

            def auth_strategy = Registry["nextcloud.authentication.userless"].call
          end
        end
      end
    end
  end
end
