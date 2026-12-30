# frozen_string_literal: true

#-- copyright
#++

module Storages
  module Adapters
    module Providers
      module Nextcloud
        module Workers
          class GroupMaintenanceJob < ApplicationJob
            include GoodJob::ActiveJobExtensions::Concurrency
            include TaggedLogging

            queue_with_priority :high
            queue_as :long_running

            good_job_control_concurrency_with(
              key: -> { "#{self.class.name}-#{arguments.last.id}" },
              enqueue_limit: 1,
              perform_limit: 1
            )

            def perform(storage)
              Services::RemoteGroupMaintenanceService.call(storage)
            end
          end
        end
      end
    end
  end
end
