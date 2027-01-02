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
  module ManagedFolderHelper
    # This module relies on having a #auth_strategy and #storage method

    def create_folder(folder_name, parent_location)
      input_data = Adapters::Input::CreateFolder.build(folder_name:, parent_location:).value_or { raise it.errors.inspect }
      Adapters::Registry["#{storage}.commands.create_folder"].call(auth_strategy:, storage:, input_data:)
                                                             .value_or { raise it.payload.inspect }
    end

    def delete_remote_folder(location)
      input_data = Adapters::Input::DeleteFolder.build(location:).value_or { raise it.errors.inspect }
      Adapters::Registry["#{storage}.commands.delete_folder"]
        .call(auth_strategy:, storage:, input_data:)
        .value_or { raise it.payload.inspect }
    end

    def get_remote_file_info(file_id)
      input_data = Adapters::Input::FileInfo.build(file_id:).value_or { raise it.errors.inspect }
      Adapters::Registry["#{storage}.queries.file_info"]
        .call(auth_strategy:, storage:, input_data:)
        .value_or { raise it.payload.inspect }
    end

    def remote_folder_id_map(folder)
      input_data = Adapters::Input::FilePathToIdMap.build(folder:, depth: 1).value_or { raise it.errors.inspect }
      Adapters::Registry["#{storage}.queries.file_path_to_id_map"]
        .call(storage:, auth_strategy:, input_data:).value_or { raise it.payload.inspect }
    end
  end
end
