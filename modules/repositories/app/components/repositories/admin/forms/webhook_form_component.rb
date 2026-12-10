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

module Repositories::Admin::Forms
  class WebhookFormComponent < StepFormComponent
    API_KEY_PLACEHOLDER = "API_KEY"
    def self.step_name = :webhook

    def webhook_url
      "#{URI.join(helpers.root_url, "webhooks/#{provider.registry_prefix}")}?key=#{API_KEY_PLACEHOLDER}"
    end

    def regenerate_path
      url_helpers.confirm_regenerate_webhook_secret_admin_settings_repository_provider_path(provider)
    end

    def done_path
      if in_wizard && !finishes_wizard?
        url_helpers.new_admin_settings_repository_provider_path(continue_wizard: provider.id)
      else
        url_helpers.edit_admin_settings_repository_provider_path(provider)
      end
    end

    def done_label = in_wizard && !finishes_wizard? ? t(:button_continue) : t(:button_finish_setup)
  end
end
