# frozen_string_literal: true

#-- copyright
#++

module Storages
  class ManagedProjectStorageJob < ApplicationJob
    include TaggedLogging
    include GoodJob::ActiveJobExtensions::Concurrency

    good_job_control_concurrency_with(
      perform_limit: 1,
      enqueue_limit: 1,
      enqueue_throttle: [1, 5.seconds],
      key: -> { "ProjectStorage-#{arguments.last.storage_id}-#{arguments.last.id}" }
    )

    def perform(project_storage)
      with_tagged_logger([self.class.name, project_storage.id]) do
        unless project_storage.managed?
          info "Project Storage #{project_storage.id} isn't automatically managed."
          return fail_error(:non_managed, { project_storage_id: })
        end

        Adapters::Registry["#{project_storage.storage}.services.managed_project_storage_sync"].call(project_storage)
      rescue Adapters::Errors::OperationNotSupported
        AutomaticallyManagedStorageSyncJob.perform_later(project_storage.storage)
      end
    end

    private

    def fail_error(code, payload)
      Failure(SimpleError.new(source: self.class.name, code:, payload:))
    end
  end
end
