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

module Storages
  module Adapters
    module Providers
      module Nextcloud
        module Services
          class ManagedProjectFolderPermissionService
            include Dry::Monads::Result(SimpleError)
            include TaggedLogging

            FILE_PERMISSIONS = OpenProject::Storages::Engine.external_file_permissions

            def self.call(project_storage)
              new(project_storage).call
            end

            def initialize(project_storage)
              @project_storage = project_storage
            end

            def call # rubocop:disable Metrics/AbcSize
              with_tagged_logger([self.class.name, @project_storage.id]) do
                project_storage_checks.bind do
                  input_data = Input::SetPermissions
                                 .build(file_id: @project_storage.project_folder_id, user_permissions: complete_permissions)
                                 .value_or { return log_validation_error(it) }

                  info "Setting permissions for #{input_data.user_permissions.count} users on folder #{input_data.file_id}..."
                  Registry["nextcloud.commands.set_permissions"].call(storage:, auth_strategy:, input_data:).alt_map do |errors|
                    log_adapter_error(errors, { permissions: input_data.user_permissions })
                    errors
                  end
                end
              end
            end

            private

            def storage = @project_storage.storage
            def auth_strategy = Registry["nextcloud.authentication.userless"].call

            def project_storage_checks
              unless @project_storage.managed?
                error "Project Storage #{@project_storage.id} isn't automatically managed. Stopping."
                return Failure(SimpleError.new(source: self.class.name, code: :non_managed))
              end

              if @project_storage.project_folder_id_duplicated?
                error(
                  "Project Storage #{@project_storage.id} has a duplicated project_folder_id #{@project_storage.project_folder_id}."
                )
                return Failure(SimpleError.new(source: self.class.name, code: :folder_id_collision))
              end

              Success(:passed_checks)
            end

            def complete_permissions
              if @project_storage.project.active?
                base_permissions + instance_admin_permissions + project_member_permissions
              else
                base_permissions
              end
            end

            def base_permissions
              [{ user_id: storage.username, permissions: FILE_PERMISSIONS },
               { group_id: storage.group, permissions: [] }]
            end

            def instance_admin_permissions
              RemoteIdentity.where(user_id: User.admin.active, integration: storage).pluck(:origin_user_id)
                            .map { |user_id| { user_id:, permissions: FILE_PERMISSIONS } }
            end

            def project_member_permissions
              filtered_users = if @project_storage.project.public? &&
                                  ProjectRole.non_member.permissions.intersect?(FILE_PERMISSIONS)
                                 identity_permissions_query(public: true)
                               else
                                 identity_permissions_query
                               end

              filtered_users.map { |(user_id, permissions)| { user_id:, permissions: } }
            end

            def identity_permissions_query(public: false, instance_admins_only: false)
              RemoteIdentifierPermissionsQuery.new(project_storage: @project_storage).call(public:, instance_admins_only:)
            end
          end
        end
      end
    end
  end
end
