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
    # The scope formats follow the naming scheme decided in docs/decisions/adr-0003-oauth-scope-semantics.md.
    # Formats for further kinds of scopes can be added here, but must respect the decisions made there.
    module OAuthScopeFormat
      class InvalidScopeFormatError < ArgumentError; end

      ##
      # Allowed segments of OpenProject's resource scopes, formatted as `op:resource:<resource>:<action>`.
      # The `op` prefix keeps them apart from other services' scopes on a shared identity provider.
      # Extending the lists is a deliberate core change. See docs/development/concepts/oauth-scopes.
      RESOURCES = %w[documents].freeze
      ACTION_FORMAT = /\A[a-z][a-z0-9_]*\z/

      class << self
        def validate_scope_format!(oauth_scope)
          unless oauth_scope.start_with?("op:")
            raise InvalidScopeFormatError, "invalid OAuth scope #{oauth_scope.inspect}: expected the prefix op:"
          end

          if oauth_scope.start_with?("op:resource:")
            validate_resource_scope_format!(oauth_scope)
          else
            raise InvalidScopeFormatError,
                  "unknown OAuth scope format #{oauth_scope.inspect}: expected op:resource:<resource>:<action>"
          end
        end

        private

        def validate_resource_scope_format!(oauth_scope)
          _prefix, _kind, resource, action, *rest = oauth_scope.split(":", -1)
          return if RESOURCES.include?(resource) &&
                    ACTION_FORMAT.match?(action.to_s) &&
                    rest.empty?

          raise InvalidScopeFormatError,
                "invalid OAuth scope #{oauth_scope.inspect}: expected op:resource:<resource>:<action> " \
                "with resource in #{RESOURCES.inspect} and a lowercase action"
        end
      end
    end
  end
end
