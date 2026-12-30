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
          RSpec.describe ManagedProjectFolderPermissionService, :disable_ssrf_filter, :webmock do
            shared_let(:admin) { create(:admin) }
            shared_let(:project_admin) { create(:user, firstname: "Project Admin") }
            shared_let(:member) { create(:user, firstname: "Member") }
            shared_let(:reader) { create(:user, firstname: "Reader Member") }
            shared_let(:non_member) { create(:user, firstname: "Non Member") }

            shared_let(:read_files_role) { create(:project_role, permissions: %i[read_files]) }
            shared_let(:file_writer_role) { create(:project_role, permissions: %i[read_files write_files]) }
            shared_let(:project_admin_role) { create(:project_role, permissions: described_class::FILE_PERMISSIONS) }
            shared_let(:non_member_role) { create(:non_member, permissions: %i[read_files]) }

            shared_let(:storage) { create(:nextcloud_storage_with_local_connection, :as_automatically_managed) }
            shared_let(:auth_source) { storage.oauth_client }

            shared_let(:project) do
              create(:project, name: "Not a Moon",
                               members: {
                                 project_admin => project_admin_role, reader => read_files_role, member => file_writer_role
                               })
            end
            shared_let(:public_project) do
              create(:project, name: "Public Project", public: true, members: { member => file_writer_role })
            end

            shared_let(:remote_identities) do
              [
                create(:remote_identity, user: admin, integration: storage, auth_source:, origin_user_id: "user0001"),
                create(:remote_identity, user: project_admin, integration: storage, auth_source:, origin_user_id: "user0002"),
                create(:remote_identity, user: reader, integration: storage, auth_source:, origin_user_id: "user0003"),
                create(:remote_identity, user: member, integration: storage, auth_source:, origin_user_id: "user0004"),
                create(:remote_identity, user: non_member, integration: storage, auth_source:, origin_user_id: "user0005")
              ]
            end

            subject(:service) { described_class }

            before do
              Adapters::Registry.stub("nextcloud.models.managed_folder_identifier", ManagedFolderIdentifierHelper::NextcloudTestIdentifier)
            end

            context "when the project_storage isn't automatically managed" do
              shared_let(:project_storage) { create(:project_storage, storage:, project:) }

              it "returns a failure(simple_error)" do
                expect(service.call(project_storage)).to be_failure
              end

              it "has a code of :non_managed" do
                result = service.call(project_storage)

                expect(result.failure.code).to eq(:non_managed)
              end

              it "makes no requests" do
                expect { service.call(project_storage) }.not_to change { WebMock.executed_requests.size }
              end
            end

            context "when the project storage is automatically managed" do
              shared_let(:project_storage) { create(:project_storage, :as_automatically_managed, storage:, project:) }

              context "when the project is private", vcr: "nextcloud/project_storage_set_permissions" do
                it "sets the remote permissions in Nextcloud" do
                  folder = create_remote_folder(project_storage)

                  project_storage.update!(project_folder_id: folder.id)
                  result = service.call(project_storage.reload)

                  expect(result).to be_success

                  set_permissions = remote_acls(folder)

                  expect(set_permissions.keys).not_to include("user0005")
                  expect(set_permissions["user0001"]).to match_array(described_class::FILE_PERMISSIONS)
                  expect(set_permissions["user0002"]).to match_array(described_class::FILE_PERMISSIONS)
                  expect(set_permissions["user0003"]).to contain_exactly(:read_files)
                  expect(set_permissions["user0004"]).to contain_exactly(:read_files, :write_files)
                ensure
                  delete_folder(folder)
                end
              end

              context "when the project is public", vcr: "nextcloud/project_storage_set_permissions_public" do
                shared_let(:project_storage) do
                  create(:project_storage, :as_automatically_managed, storage:, project: public_project)
                end

                it "gives access to all users that have file permissions in any project" do
                  folder = create_remote_folder(project_storage)

                  project_storage.update!(project_folder_id: folder.id)
                  result = service.call(project_storage.reload)

                  expect(result).to be_success

                  set_permissions = remote_acls(folder)

                  aggregate_failures do
                    expect(set_permissions["user0001"]).to match_array(described_class::FILE_PERMISSIONS)
                    expect(set_permissions["user0002"]).to contain_exactly(:read_files)
                    expect(set_permissions["user0003"]).to contain_exactly(:read_files)
                    expect(set_permissions["user0004"]).to contain_exactly(:read_files, :write_files)
                    expect(set_permissions["user0005"]).to contain_exactly(:read_files)
                  end
                ensure
                  delete_folder(folder)
                end
              end

              context "when the project is archived", vcr: "nextcloud/project_storage_set_permissions_archived" do
                it "removes all permissions from the project users" do
                  folder = create_remote_folder(project_storage)
                  project_storage.update!(project_folder_id: folder.id)
                  project_storage.project.toggle!(:active)

                  result = service.call(project_storage.reload)

                  expect(result).to be_success
                  set_permissions = remote_acls(folder)

                  aggregate_failures do
                    expect(set_permissions.keys).to contain_exactly("OpenProject")
                    expect(set_permissions["OpenProject"]).to match_array(described_class::FILE_PERMISSIONS)
                  end
                ensure
                  delete_folder(folder)
                end
              end

              context "when project storage has a duplicated folder id" do
                let(:project_storage) { create(:project_storage, :as_automatically_managed, storage:, project_folder_id: "-1") }

                before { create(:project_storage, storage:, project_folder_id: "-1") }

                it "returns a failure(simple_error)" do
                  expect(service.call(project_storage)).to be_failure
                end

                it "has a code of :non_managed" do
                  result = service.call(project_storage)

                  expect(result.failure.code).to eq(:folder_id_collision)
                end

                it "makes no requests" do
                  expect { service.call(project_storage) }.not_to change { WebMock.executed_requests.size }
                end
              end
            end

            private

            def auth_strategy = Registry["nextcloud.authentication.userless"].call

            def create_remote_folder(project_storage)
              input_data = Input::CreateFolder.build(folder_name: project_storage.managed_project_folder_path,
                                                     parent_location: "/").value_or { fail it.inspect }

              Registry["nextcloud.commands.create_folder"].call(storage:, auth_strategy:, input_data:)
                                                          .value_or { fail it.inspect }
            end

            def delete_folder(folder)
              return if folder.nil?

              input_data = Input::DeleteFolder.build(location: folder.location).value_or { fail it }
              Registry["nextcloud.commands.delete_folder"].call(storage:, auth_strategy:, input_data:).value_or { fail it }
            end

            def remote_acls(folder)
              response = Authentication[auth_strategy].call(storage:, http_options: {
                                                              headers: {
                                                                "Accept" => "application/xml", "OCS-APIRequest" => "true"
                                                              }
                                                            }) do |http|
                http.request(:propfind, folder_uri(folder), xml: request_xml).raise_for_status
              end

              acls = response.xml.xpath("//nc:acl-list").children.filter_map do |acl|
                next if acl.xpath("nc:acl-mapping-type").inner_text == "group"

                [acl.xpath("nc:acl-mapping-id").inner_text, acl.xpath("nc:acl-permissions").inner_text.to_i]
              end.to_h

              acls.transform_values { reverse_bitmask(it) }
            end

            def reverse_bitmask(acl)
              Commands::SetPermissionsCommand::PERMISSIONS_MAP.filter_map do |(permission, bit)|
                next if acl & bit != bit

                permission
              end
            end

            def folder_uri(folder)
              UrlBuilder.url(storage.uri, "remote.php/dav/files", storage.username, folder.location)
            end

            def request_xml
              Nokogiri::XML::Builder.new do |xml|
                xml["d"].propfind(
                  "xmlns:d" => "DAV:", "xmlns:oc" => "http://owncloud.org/ns", "xmlns:nc" => "http://nextcloud.org/ns"
                ) do
                  xml["d"].prop { xml["nc"].send(:"acl-list") }
                end
              end.to_xml
            end
          end
        end
      end
    end
  end
end
