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

module Documents
  module OAuth
    class GenerateTokenService < BaseServices::BaseCallable
      def initialize(user:, readonly:)
        super()

        @user = user
        @readonly = readonly
      end

      def perform
        application_result = EnsureApplicationService.new.call
        return application_result unless application_result.success?

        application = application_result.result

        token = create_access_token(application)

        if token.persisted?
          ServiceResult.success(result: token)
        else
          ServiceResult.failure(errors: token.errors)
        end
      end

      private

      def create_access_token(application)
        application.access_tokens.create(
          resource_owner_id: @user.id,
          scopes: scopes.join(" "),
          expires_in: 5.minutes.to_i
        )
      end

      def scopes
        if @readonly
          [OpenProject::Documents::READ_DOCUMENTS_OAUTH_SCOPE]
        else
          [OpenProject::Documents::READ_DOCUMENTS_OAUTH_SCOPE, OpenProject::Documents::WRITE_DOCUMENTS_OAUTH_SCOPE]
        end
      end
    end
  end
end
