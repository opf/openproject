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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Repositories::Admin::DeployTargets
  class RowComponent < OpPrimer::BorderBoxRowComponent
    alias_method :deploy_target, :model

    def row_css_id = ActionView::RecordIdentifier.dom_id(deploy_target)

    def name
      safe_join(
        [
          render(Primer::Beta::Text.new(font_weight: :bold, display: :block)) { deploy_target.name },
          render(Primer::Beta::Link.new(href: deploy_target.url, target: "_blank", font_size: :small)) do
            deploy_target.url
          end
        ]
      )
    end

    delegate :repository, to: :deploy_target

    def last_deployed_at
      deployed_at = deploy_target.last_deployed_at
      return t(".never_deployed") if deployed_at.nil?

      helpers.format_time(deployed_at)
    end

    def button_links
      [
        render(
          Primer::Beta::IconButton.new(
            icon: :trash,
            tag: :a,
            scheme: :invisible,
            href: url_helpers.confirm_destroy_admin_settings_repository_provider_deploy_target_path(
              deploy_target.provider_id, deploy_target
            ),
            aria: { label: I18n.t(:button_delete) },
            test_selector: "repository-deploy-target-delete-button",
            data: { controller: "async-dialog" }
          )
        )
      ]
    end
  end
end
