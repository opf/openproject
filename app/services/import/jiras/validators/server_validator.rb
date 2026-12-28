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

module Import
  module Jiras
    module Validators
      class ServerValidator < HealthReports::ValidatorGroup
        SUPPORTED_VERSIONS = Gem::Requirement.new(">= 8", "< 12")
        BASIC_AUTH_ONLY_VERSIONS = Gem::Requirement.new("< 9")

        def self.key = :server

        private

        def validate
          register_checks(:reachable, :credentials_accepted, :responds_as_jira, :version_supported, :auth_method_supported)
          check_reachable_and_credentials
          check_responds_as_jira
          check_version_supported
          check_auth_method_supported
        end

        def check_reachable_and_credentials
          subject.client.myself
          pass_check(:reachable)
          pass_check(:credentials_accepted)
        rescue Import::JiraClient::ConnectionError => e
          fail_check(:reachable, e.reason, context: e.context)
        rescue Import::JiraClient::UnauthorizedError, Import::JiraClient::ForbiddenError => e
          pass_check(:reachable)
          fail_check(:credentials_accepted, e.reason, context: e.context)
        rescue Import::JiraClient::Error
          pass_check(:reachable)
          skip_check(:credentials_accepted)
        end

        def check_responds_as_jira
          @server_info = subject.client.server_info
          return pass_check(:responds_as_jira) if @server_info.is_a?(Hash) && @server_info.key?("version")

          fail_check(:responds_as_jira, :not_jira)
        rescue Import::JiraClient::Error => e
          fail_check(:responds_as_jira, e.reason, context: e.context)
        end

        def check_version_supported
          return warn_check(:version_supported, :jira_cloud) if cloud?
          return warn_check(:version_supported, :unknown_version) if version.nil?
          return pass_check(:version_supported) if SUPPORTED_VERSIONS.satisfied_by?(version)

          warn_check(:version_supported, :unsupported_version, context: { version: version.to_s })
        end

        def check_auth_method_supported
          if subject.auth_method_bearer? && basic_auth_only_version?
            fail_check(:auth_method_supported, :basic_auth_required, context: { version: version.to_s })
          else
            pass_check(:auth_method_supported)
          end
        end

        def cloud?
          @server_info["deploymentType"] == "Cloud"
        end

        def basic_auth_only_version?
          version && BASIC_AUTH_ONLY_VERSIONS.satisfied_by?(version)
        end

        def version
          Gem::Version.new(reported_version) if reported_version.present? && Gem::Version.correct?(reported_version)
        end

        def reported_version
          Array(@server_info["versionNumbers"]).join(".").presence || @server_info["version"].to_s
        end
      end
    end
  end
end
