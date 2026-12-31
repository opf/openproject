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
  class ManagedProjectStorageJob < ApplicationJob
    include TaggedLogging
    include GoodJob::ActiveJobExtensions::Concurrency

    good_job_control_concurrency_with(
      perform_limit: 1,
      enqueue_limit: 1,
      enqueue_throttle: [1, 5.seconds],
      key: -> { "ProjectStorage-#{arguments.last.storage_id}-#{arguments.last.id}" }
    )

    retry_on GoodJob::ActiveJobExtensions::Concurrency::ConcurrencyExceededError, wait: 5, attempts: 5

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
