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

module AuthProviders
  class LoginLogComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers

    FAILURE_LIMIT = 10

    alias_method :provider, :model

    def render?
      AuthProviderLoginLog.enabled?
    end

    private

    def last_success
      @last_success ||= provider.login_logs.where(success: true).newest_first.first
    end

    def failures
      @failures ||= provider.login_logs.failed.newest_first.limit(FAILURE_LIMIT).to_a
    end

    def failure_count
      @failure_count ||= provider.login_logs.failed.count
    end

    def retention
      helpers.distance_of_time_in_words(OpenProject::Configuration[:auth_provider_login_log_retention_seconds].to_i)
    end
  end
end
