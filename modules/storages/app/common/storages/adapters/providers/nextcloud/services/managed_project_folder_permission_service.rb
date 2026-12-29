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
          class ManagedProjectFolderPermissionService < BaseService
            FILE_PERMISSIONS = OpenProject::Storages::Engine.external_file_permissions

            def self.call(project_storage)
              new(project_storage).call
            end

            def initialize(project_storage)
              super()
              @project_storage = project_storage
            end

            def call
              unless @project_storage.project_folder_automatic?
                @result.result = :non_managed
                return @result
              end

              complete_permissions = base_permissions + instance_admin_permissions + project_member_permissions
              input_data = Input::SetPermissions
                             .build(file_id: @project_storage.project_folder_id, user_permissions: complete_permissions)
                             .value_or { return add_validation_error(it) }

              set_permissions_command.call(auth_strategy:, input_data:).or { add_error(:base, it) }
              @result
            end

            private

            def storage = @project_storage.storage
            def auth_strategy = Registry["nextcloud.authentication.userless"].call
            def set_permissions_command = Registry["nextcloud.commands.set_permissions"].new(storage)

            def base_permissions
              [{ user_id: storage.username, permissions: FILE_PERMISSIONS },
               { group_id: storage.group, permissions: [] }]
            end

            def instance_admin_permissions
              RemoteIdentity.where(user_id: User.admin.active).pluck(:origin_user_id)
                            .map { |user_id| { user_id:, permissions: FILE_PERMISSIONS } }
            end

            def project_member_permissions
              base_filter = " AND ri.user_id NOT IN (#{User.admin.active.select(:id).to_sql})"

              filter = if @project_storage.project.public?
                         base_filter
                       else
                         base_filter + " AND m.project_id = #{@project_storage.project_id}"
                       end

              identity_permissions_query(filter).map { |(user_id, permissions)| { user_id:, permissions: } }
            end

            def identity_permissions_query(user_filter_fragment)
              query = <<~SQL.squish
                        SELECT ri.origin_user_id,
                               array_agg(DISTINCT(rp.permission)) as permissions
                        FROM remote_identities ri
                         INNER JOIN members m ON ri.user_id = m.user_id
                         INNER JOIN member_roles mr ON m.id = mr.member_id
                         INNER JOIN role_permissions rp ON mr.role_id = rp.role_id
                WHERE ri.integration_id = #{@project_storage.storage_id}
                  AND rp.permission IN ('read_files', 'write_files', 'create_files', 'delete_files', 'share_files')
                  #{user_filter_fragment}
                GROUP BY ri.origin_user_id
              SQL

              ActiveRecord::Base.connection.select_all(query).cast_values
            end
          end
        end
      end
    end
  end
end
