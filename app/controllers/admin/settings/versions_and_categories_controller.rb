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
  class VersionsAndCategoriesController < ::Admin::SettingsController
    include OpTurbo::ComponentStream

    current_menu_item :show do
      :versions_and_categories
    end

    before_action :require_multiple_categories_flag,
                  only: %i[enable_multiple_categories confirm_categories_dialog enable_multiple_values confirm_values_dialog]

    def show
      @target_versions_state = target_versions_state
      @categories_state = categories_state
    end

    def enable_multiple_versions
      unless Setting.work_package_multiple_versions?
        result = Settings::UpdateService.new(user: current_user).call(work_package_multiple_versions: "1")
        Rails.logger.error(result.message) unless result.success?
      end

      replace_page_via_turbo_stream
      respond_with_turbo_streams
    end

    def confirm_dialog
      respond_with_dialog WorkPackages::Admin::Settings::EnableMultipleVersionsDialogComponent.new
    end

    def enable_multiple_categories
      unless Setting.work_package_multiple_categories?
        result = Settings::UpdateService.new(user: current_user).call(work_package_multiple_categories: "1")
        Rails.logger.error(result.message) unless result.success?
      end

      replace_page_via_turbo_stream
      respond_with_turbo_streams
    end

    def confirm_categories_dialog
      respond_with_dialog WorkPackages::Admin::Settings::EnableMultipleCategoriesDialogComponent.new
    end

    def enable_multiple_values
      if combined_action_available?
        result = Settings::UpdateService.new(user: current_user).call(
          work_package_multiple_versions: "1",
          work_package_multiple_categories: "1"
        )
        Rails.logger.error(result.message) unless result.success?
      end

      replace_page_via_turbo_stream
      respond_with_turbo_streams
    end

    def confirm_values_dialog
      respond_with_dialog WorkPackages::Admin::Settings::EnableMultipleValuesDialogComponent.new
    end

    private

    def combined_action_available?
      WorkPackages::Admin::Settings::VersionsAndCategoriesComponent.combined_action_available?(
        target_versions_state:,
        categories_state:
      )
    end

    def require_multiple_categories_flag
      render_404 unless OpenProject::FeatureDecisions.work_package_multiple_categories_active?
    end

    def categories_state
      return :planned unless OpenProject::FeatureDecisions.work_package_multiple_categories_active?

      Setting.work_package_multiple_categories? ? :completed : :action_required
    end

    def replace_page_via_turbo_stream
      replace_via_turbo_stream(
        component: WorkPackages::Admin::Settings::VersionsAndCategoriesComponent.new(
          target_versions_state:,
          categories_state:
        )
      )
    end

    def target_versions_state
      Setting.work_package_multiple_versions? ? :completed : :action_required
    end
  end
end
