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

module OpenProject
  module Authentication
    ##
    # Registry of OpenProject's own OAuth scopes, e.g. those restricted to a Warden scope.
    # See docs/development/concepts/oauth-scopes.
    module OAuthScopes
      class << self
        ##
        # Registers an OAuth scope that authenticates for the given Warden scope, but only grants
        # access to endpoints opting in via `route_setting :oauth_scopes`. The scope is always
        # internal, i.e. it can't be assigned to OAuth applications.
        # Raises an ArgumentError on an invalid format or an unknown Warden scope.
        #
        # @param [String] oauth_scope The OAuth scope, formatted as `op:<kind>:<resource>:<action>`.
        # @param [Symbol] restricted_to The Warden scope (see `OpenProject::Authentication::Scope`).
        def register_restricted(oauth_scope, restricted_to:)
          oauth_scope = oauth_scope.to_s
          OAuthScopeFormat.validate_scope_format!(oauth_scope)
          unless Scope.values.include?(restricted_to) # rubocop:disable Performance/InefficientHashSearch
            raise ArgumentError, "unknown Warden scope: #{restricted_to}"
          end

          Doorkeeper.configuration.scopes.add(oauth_scope)
          internal_oauth_scope_registry << oauth_scope
          restricted_oauth_scope_registry[restricted_to] << oauth_scope
        end

        ##
        # @param [Symbol] warden_scope The Warden scope.
        # @return [Array<String>] The OAuth scopes restricted to the given Warden scope.
        def restricted_for(warden_scope)
          restricted_oauth_scope_registry.fetch(warden_scope, []).to_a
        end

        ##
        # @return [Array<String>] The OAuth scopes that can't be assigned to OAuth applications.
        def internal
          internal_oauth_scope_registry.to_a
        end

        private

        def restricted_oauth_scope_registry
          @restricted_oauth_scope_registry ||= Hash.new { |hash, key| hash[key] = Set.new }
        end

        def internal_oauth_scope_registry
          @internal_oauth_scope_registry ||= Set.new
        end
      end
    end
  end
end
