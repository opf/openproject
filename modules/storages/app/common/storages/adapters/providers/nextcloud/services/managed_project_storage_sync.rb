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
          class ManagedProjectStorageSync
            include Dry::Monads::Result(SimpleError)

            def self.call(project_storage)
              new(project_storage).call
            end

            def initialize(project_storage)
              @project_storage = project_storage
              @storage = project_storage.storage
              @project = project_storage.project
              @base_error = SimpleError.new(source: self.class, code: nil)
            end

            def call
              prepare_folder.bind { set_folder_permissions }

              enqueue_group_maintenance_job
            end

            private

            def prepare_folder
              ManagedProjectFolderCreationService.call(@project_storage)
            end

            def set_folder_permissions
              ManagedProjectFolderPermissionService.call(@project_storage)
            end

            def enqueue_group_maintenance_job
              Workers::GroupMaintenanceJob.perform_later(@storage)
            end
          end
        end
      end
    end
  end
end
