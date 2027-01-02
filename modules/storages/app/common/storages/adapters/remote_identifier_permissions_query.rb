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
    class RemoteIdentifierPermissionsQuery
      def initialize(project_storage: nil, storage: nil)
        raise(ArgumentError, "please pass either storage or project storage") unless project_storage.blank? ^ storage.blank?

        @project_storage = project_storage
        @storage = storage
      end

      def call(public: false, instance_admins_only: false)
        binds = if @storage
                  [instance_admins_only, @storage.id]
                else
                  [instance_admins_only, @project_storage.storage_id, @project_storage.project_id]
                end

        ActiveRecord::Base.connection.select_all(query(public:), nil, binds).cast_values
      end

      private

      def query(public: false)
        public_part = "OR m.user_id IS NULL AND r.builtin = 1"
        project_part = "AND m.project_id = $3"

        <<~SQL.squish
          SELECT ri.origin_user_id, ARRAY_AGG(DISTINCT (rp.permission))
          FROM users u
             LEFT JOIN remote_identities ri ON u.id = ri.user_id
             LEFT JOIN members m
                       ON (u.id = m.user_id #{project_part if @project_storage} AND m.entity_type IS NULL AND m.entity_id IS NULL)
             LEFT JOIN member_roles mr ON m.id = mr.member_id
             LEFT JOIN roles r ON (r.id = mr.role_id #{public_part if public})
             LEFT JOIN role_permissions rp ON r.id = rp.role_id
          WHERE rp.permission IN ('read_files', 'write_files', 'create_files', 'delete_files', 'share_files')
            AND ri.integration_id = $2
            AND ri.integration_type = 'Storages::Storage'
            AND u.type = 'User' AND u.status = 1 AND u.admin = $1
          GROUP BY ri.origin_user_id
        SQL
      end
    end
  end
end
