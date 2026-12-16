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

module StatusReporting
  class HealthCheck
    def initialize(connection:, user:)
      @connection = connection
      @remote_client = RemoteClient.new(connection:, user:)
    end

    def call
      result = @remote_client.check
      results = result.success? ? successful_checks(result.result) : failed_checks(result.result)
      @connection.health_reports.create!(results: [HealthReport::ResultGroup.new(key: :target, results:)])
    end

    private

    def successful_checks(state)
      case state
      when :connected
        [HealthReport::Result.success(:api), HealthReport::Result.success(:oauth)]
      when :authorization_needed
        [HealthReport::Result.success(:api), HealthReport::Result.warning(:oauth, :authorization_needed, {})]
      when :api_requires_authorization
        [HealthReport::Result.warning(:api, :api_requires_authorization, {}), HealthReport::Result.skipped(:oauth)]
      end
    end

    def failed_checks(error)
      if error == :invalid_authorization
        [HealthReport::Result.skipped(:api), HealthReport::Result.failure(:oauth, :authorization_needed, {})]
      else
        [HealthReport::Result.failure(:api, error, {}), HealthReport::Result.skipped(:oauth)]
      end
    end
  end
end
