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

module Admin
  class TextActionsController < ::ApplicationController
    include AI::TextActions::ManagesTextActions

    before_action :require_admin
    before_action :require_ai_text_actions_feature

    guard_enterprise_feature(ENTERPRISE_FEATURE, except: :index) do
      redirect_to action: :index
    end

    before_action :find_text_action, only: %i[edit update deletion_dialog destroy toggle drop] # rubocop:disable Rails/LexicallyScopedActionFilter

    menu_item :text_actions

    layout "admin"

    def toggle_user_defined
      result = ::Settings::UpdateService
                 .new(user: current_user)
                 .call(ai_text_actions_user_defined: boolean_param(:value) ? "1" : "0")

      render_error_flash_message_via_turbo_stream(message: result.errors.full_messages.join(" ")) if result.failure?
      update_via_turbo_stream(component: Admin::TextActions::UserDefinedSettingComponent.new)
      respond_with_turbo_streams do |format|
        format.html { redirect_to action: :index }
      end
    end

    private

    def text_actions_scope
      AI::TextAction.instance
    end

    def build_text_action
      AI::TextAction.new
    end
  end
end
