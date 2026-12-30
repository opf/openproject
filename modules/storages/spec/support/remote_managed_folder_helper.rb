# frozen_string_literal: true

#-- copyright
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
