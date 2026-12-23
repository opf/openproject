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

class Projects::Settings::BacklogSharingsController < Projects::SettingsController
  menu_item :settings_backlogs

  def show; end

  def update
    call = Projects::UpdateService
      .new(model: @project, user: current_user, contract_class: ::Backlogs::Projects::BacklogSettingsContract)
      .call(backlog_settings_params)

    if call.success?
      flash[:notice] = I18n.t(:notice_successful_update)
      redirect_to project_settings_backlog_sharing_path(@project)
    else
      flash.now[:error] = I18n.t(:notice_unsuccessful_update_with_reason, reason: call.message)
      render action: :show, status: :unprocessable_content
    end
  end

  private

  def backlog_settings_params
    params.expect(project: permitted_backlog_settings)
  end

  def permitted_backlog_settings
    if OpenProject::FeatureDecisions.team_managed_sprints_active?
      %i[sprint_sharing sprint_management]
    else
      %i[sprint_sharing]
    end
  end
end
