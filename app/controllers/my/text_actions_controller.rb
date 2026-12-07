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

module My
  class TextActionsController < ::ApplicationController
    include AI::TextActions::ManagesTextActions

    before_action :require_login
    no_authorization_required! :index, :new, :create, :edit, :update, :deletion_dialog, :destroy,
                               :toggle, :enable_all, :disable_all, :drop

    before_action :require_ai_text_actions_feature
    before_action :require_text_assistant_enterprise_feature
    # rubocop:disable Rails/LexicallyScopedActionFilter
    before_action :require_user_defined_actions_allowed, except: :index
    before_action :find_text_action, only: %i[edit update deletion_dialog destroy toggle drop]
    # rubocop:enable Rails/LexicallyScopedActionFilter

    menu_item :text_actions

    layout "my"

    def self.menu_visible?
      OpenProject::FeatureDecisions.ai_text_actions_active? &&
        EnterpriseToken.allows_to?(ENTERPRISE_FEATURE) &&
        AI::TextTransforms::Availability.user_defined_allowed?
    end

    private

    def text_actions_scope
      AI::TextAction.personal_for(current_user)
    end

    def build_text_action
      AI::TextAction.new(user: current_user)
    end

    def personal_text_actions?
      true
    end

    def require_text_assistant_enterprise_feature
      render_404 unless EnterpriseToken.allows_to?(ENTERPRISE_FEATURE)
    end

    def require_user_defined_actions_allowed
      render_403 unless AI::TextTransforms::Availability.user_defined_allowed?
    end
  end
end
