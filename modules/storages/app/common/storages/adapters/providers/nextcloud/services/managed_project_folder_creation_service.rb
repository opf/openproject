# frozen_string_literal: true

#-- copyright
#++

module Storages
  module Adapters
    module Providers
      module Nextcloud
        module Services
          class ManagedProjectFolderCreationService
            include Dry::Monads::Result(SimpleError)
            include TaggedLogging

            def self.call(project_storage)
              new(project_storage).call
            end

            def initialize(project_storage)
              @project_storage = project_storage
              @storage = project_storage.storage
            end

            def call
              with_tagged_logger([self.class.name, @project_storage.id]) do
                return Success(:project_archived) unless @project_storage.project.active?

                project_storage_checks.bind do
                  get_remote_folders.bind do |remote_folders|
                    create_or_rename_folder(remote_folders)
                  end
                end
              end
            end

            private

            attr_reader :storage

            def create_or_rename_folder(remote_folders)
              inverted_map = remote_folders.transform_values(&:id).invert
              case inverted_map[@project_storage.project_folder_id]
              when nil
                create_folder
              when @project_storage.managed_project_folder_path.chop # NC implementation has a trailing slash
                Success()
              else
                rename_folder
              end
            end

            def rename_folder
              info "Renaming folder to #{@project_storage.managed_project_folder_name}."
              Input::RenameFile
                .build(location: @project_storage.project_folder_id, new_name: @project_storage.managed_project_folder_name)
                .bind do |input_data|
                  Registry["nextcloud.commands.rename_file"].call(storage:, auth_strategy:, input_data:)
                end
            end

            def create_folder
              info "Creating folder #{@project_storage.managed_project_folder_name}."
              Input::CreateFolder
                .build(folder_name: @project_storage.managed_project_folder_name, parent_location: storage.group_folder)
                .bind do |input_data|
                Registry["nextcloud.commands.create_folder"].call(storage:, auth_strategy:, input_data:).fmap do |folder|
                  audit_last_project_folder(folder)
                end
              end
            end

            def audit_last_project_folder(folder)
              info "Preserving the last known good project folder id"
              ApplicationRecord.transaction do
                last_project_folder = LastProjectFolder.find_or_initialize_by(
                  project_storage_id: @project_storage.id, mode: @project_storage.project_folder_mode
                )

                success = last_project_folder.update(origin_folder_id: folder.id) &&
                          last_project_folder.project_storage.update(project_folder_id: folder.id)

                unless success
                  error "Saving the LastProjectFolder record failed"
                  raise ActiveRecord::Rollback
                end
              end

              folder
            end

            def remote_folder
              Input::FileInfo.build(file_id: @project_storage.project_folder_id).bind do |input_data|
                Registry["nextcloud.queries.file_info"].call(storage:, auth_strategy:, input_data:)
              end
            end

            def get_remote_folders
              Input::FilePathToIdMap.build(folder: @storage.group_folder, depth: 1).bind do |input_data|
                Registry["nextcloud.queries.file_path_to_id_map"].call(storage:, auth_strategy:, input_data:)
              end
            end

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

            def auth_strategy = Registry["nextcloud.authentication.userless"].call
          end
        end
      end
    end
  end
end
