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
  class ProjectProvisionsController < ApplicationController
    before_action :require_login
    load_and_authorize_with_permission_in_project :edit_project
    before_action :require_status_reporting

    def create
      configuration = ProjectConfiguration.new(@project, current_user:).export
      connection = Connection.find(params.expect(:connection_id))
      result = RemoteClient.new(connection:, user: current_user).provision_project(configuration)

      redirect_to settings_path, **provision_flash(result, connection), status: :see_other
    rescue ProjectConfiguration::Unauthorized
      render_403(message: t("status_reporting.project_setup.denied"))
    end

    private

    def require_status_reporting
      return if @project.module_enabled?(:status_reporting)

      redirect_to settings_path, alert: t("status_reporting.project_setup.module_disabled"), status: :see_other
    end

    def provision_flash(result, connection)
      if result.success?
        { notice: t("status_reporting.project_setup.provisioned", destination: connection.name) }
      else
        { alert: result.message }
      end
    end

    def settings_path = project_settings_general_path(@project)
  end
end
