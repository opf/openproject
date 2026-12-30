#-- copyright
#++

module Storages
  module Adapters
    module Providers
      module Nextcloud
        module Services
          class RemoteGroupMaintenanceService
            include Dry::Monads::Result(SimpleError)
            include TaggedLogging

            def self.call(storage)
              new(storage).call
            end

            def initialize(storage)
              @storage = storage
            end

            def call
              with_tagged_logger([self.class.name, storage.id]) do
                get_group_users.bind do |remote_users|
                  local_users = local_users_and_admins

                  (remote_users - local_users).each { |user| remove_user_from_remote_group(user) }
                  (local_users - remote_users).each { |user| add_user_to_remote_group(user) }
                end
              end
            end

            private

            def local_users_and_admins
              local_admins = RemoteIdentity.where(user_id: User.admin.active, integration: @storage).pluck(:origin_user_id)
              allowed_remote_identities | local_admins | [@storage.username]
            end

            def remove_user_from_remote_group(user)
              input_data = Input::RemoveUserFromGroup.build(group: @storage.group, user:).value_or do |error|
                info "Failed validation when removing user #{user} from group."
                return log_validation_error(error)
              end

              info "Removing user #{user} from #{@storage.group} group"
              Commands::RemoveUserFromGroupCommand.call(storage: @storage, auth_strategy:, input_data:).or do |error|
                info "Impossible to remove user #{user} from the group. Error: #{error.code} #{error.payload}"
                log_adapter_error(error)
              end
            end

            def add_user_to_remote_group(user)
              input_data = Input::AddUserToGroup.build(group: @storage.group, user:).value_or do |error|
                info "Failed validation when adding user #{user} from group. Error: #{error.messages.to_h}"
                return validation_to_simple_error(error)
              end

              info "Adding user #{user} to #{@storage.group} group"
              Commands::AddUserToGroupCommand.call(storage: @storage, auth_strategy:, input_data:).or do |error|
                log_adapter_error(error)
              end
            end

            def allowed_remote_identities
              info "Loading all remote identifiers for the storage"
              ::Storages::Adapters::RemoteIdentifierPermissionsQuery.new(storage: @storage).call(public: true).map(&:first)
            end

            def get_group_users
              info "Retrieving users that are part of the #{@storage.group} group"
              input_data = Adapters::Input::GroupUsers.build(group: @storage.group).value_or do |error|
                validation_to_simple_error(error)
              end

              Queries::GroupUsersQuery.call(storage: @storage, auth_strategy:, input_data:).or do |error|
                log_adapter_error(error)
                Failure(error)
              end
            end

            def auth_strategy = Registry["nextcloud.authentication.userless"].call

            # rubocop:disable-next Rails/DeprecatedActiveModelErrorsMethods
            def validation_to_simple_error(validation)
              log_validation_error(validation)
              Failure(SimpleError.new(source: self.class.name, code: :validation, payload: validation.errors.to_h))
            end
          end
        end
      end
    end
  end
end
