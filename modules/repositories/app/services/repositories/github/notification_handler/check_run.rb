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

module Repositories::Github
  module NotificationHandler
    class CheckRun
      include Repositories::NotificationHandlerHelper

      def process(params)
        payload = wrap_payload(params)
        provider = Repositories::Provider.find(payload.repository_provider_id)
        merge_requests = tracked_merge_requests(payload, provider)
        return if merge_requests.empty?

        Repositories::Github::UpsertPipelineService.new.call(payload.check_run, repository: payload.repository,
                                                                                provider:, merge_requests:)
      end

      private

      # Check runs of pull requests from forks list no pull requests, so their pipelines are not tracked.
      def tracked_merge_requests(payload, provider)
        pull_request_ids = payload.check_run.pull_requests.map { it.id.to_s }
        provider.merge_requests.where(external_id: pull_request_ids).to_a
      end
    end
  end
end
