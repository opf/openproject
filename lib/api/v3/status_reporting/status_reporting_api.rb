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

module API
  module V3
    module StatusReporting
      class StatusReportingAPI < ::API::OpenProjectAPI
        helpers do
          def allowed_unauthenticated_route?
            request.get?
          end

          def receive_status_reporting(&)
            oauth = OpenProject::Authentication::Strategies::Warden::DoorkeeperOAuth
            application_id = env[oauth::USER_APPLICATION_ID_ENV_KEY]
            raise ::API::Errors::Unauthenticated unless application_id

            result = ::StatusReporting::ReceiveService.new(application_id:, payload: request_body).call(&)
            raise ::API::Errors::ErrorBase.create_and_merge_errors(result.errors) if result.failure?

            result.result
          end
        end

        resource :status_reporting do
          get do
            { format: "openreport", formatVersion: "0.1" }
          end

          post :reports do
            result = receive_status_reporting do |transfer|
              ::StatusReporting::ImportReportService.new(user: current_user, payload: request_body, transfer:).call
            end

            status result.created ? 201 : 200
            { workPackageId: result.work_package.id, replayed: result.replayed }
          end

          post :projects do
            project = receive_status_reporting do |transfer|
              result = ::StatusReporting::ProvisionProjectService.new(user: current_user).call(payload: request_body)
              transfer.ensure_success(result)
              transfer.bind_project(result.result)
              result
            end

            status 200
            { projectId: project.id, identifier: project.identifier }
          end
        end
      end
    end
  end
end
