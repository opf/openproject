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

module Admin::Settings
  class NewProjectSettingsController < ::Admin::SettingsController
    menu_item :new_project_settings

    # POST although nothing changes: the edited form arrives as the body, as for every other
    # live preview built on refresh-on-form-changes.
    def form
      render turbo_stream: turbo_stream.replace(
        "new-project-settings-form",
        partial: "admin/settings/new_project_settings/settings",
        locals: { submitted: params.fetch(:settings, {}) },
        method: :morph
      )
    end

    private

    # A form submitted before its locks were refreshed can lack the dependencies of the
    # selected modules, so they are added here rather than rejecting the save.
    def settings_params
      super.tap do |settings|
        modules = settings[:default_projects_modules]

        next if modules.blank?

        settings[:default_projects_modules] = OpenProject::AccessControl.available_modules_with_dependencies(modules)
      end
    end
  end
end
