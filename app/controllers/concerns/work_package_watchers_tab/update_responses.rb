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

module WorkPackageWatchersTab
  module UpdateResponses
    extend ActiveSupport::Concern

    private

    def respond_with_watchers_tab_update(message: I18n.t(:notice_successful_update), form_errors: nil)
      @work_package.reload

      replace_via_turbo_stream(component: WorkPackageWatchersTab::IndexComponent.new(work_package: @work_package))
      replace_via_turbo_stream(
        component: WorkPackages::Details::UpdateCounterComponent.new(work_package: @work_package, menu_name: "watchers")
      )

      if form_errors.present?
        update_via_turbo_stream(
          component: WorkPackageWatchersTab::AddWatcherFormComponent.new(work_package: @work_package, errors: form_errors),
          status: :unprocessable_content
        )
      else
        render_success_flash_message_via_turbo_stream(message:)
      end

      respond_with_turbo_streams
    end
  end
end
