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
    ##
    # Service to ensure the existence of the Documents OAuth application.
    #
    # This service is responsible for finding or creating a Doorkeeper OAuth application
    # that is used for authenticating the YJS provider with the OpenProject API.
    # The application is created as a confidential client with the read and write documents scopes.
    class EnsureApplicationService < BaseServices::BaseCallable
      APPLICATION_NAME = "Documents OAuth Application"
      APPLICATION_UID = "documents_yjs_provider"
      SCOPES = [
        OpenProject::Documents::READ_DOCUMENTS_OAUTH_SCOPE,
        OpenProject::Documents::WRITE_DOCUMENTS_OAUTH_SCOPE
      ].freeze

      def perform
        application = find_or_create_application

        if application.persisted? && application.errors.empty?
          ServiceResult.success(result: application)
        else
          ServiceResult.failure(errors: application.errors)
        end
      end

      private

      def find_or_create_application
        existing = Doorkeeper::Application.find_by(uid: APPLICATION_UID)
        return ensure_documents_scopes(existing) if existing

        create_application
      end

      def ensure_documents_scopes(application)
        return application if application.scopes.to_a.to_set == SCOPES.to_set

        ::OAuth::Applications::UpdateService
          .new(model: application, user: User.system)
          .call(scopes: SCOPES.join(" "))
          .result
      end

      def create_application
        result = ::OAuth::Applications::CreateService
          .new(user: User.system)
          .call(
            uid: APPLICATION_UID,
            name: APPLICATION_NAME,
            redirect_uri: "urn:ietf:wg:oauth:2.0:oob",
            scopes: SCOPES.join(" "),
            confidential: true,
            owner: User.system
          )

        result.result
      end
    end
  end
end
