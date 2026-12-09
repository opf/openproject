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

module Repositories::Admin
  class ProviderHeaderComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers

    alias_method :provider, :model

    options :selected

    def breadcrumbs_items
      [
        { href: url_helpers.admin_index_path, text: t(:label_administration) },
        { href: url_helpers.admin_settings_repository_providers_path, text: t("repositories.admin.menu") },
        provider.name
      ]
    end

    def tabs
      if OpenProject::FeatureDecisions.deploy_targets_active? && provider.supports_deploy_targets?
        [
          { name: "details", path: url_helpers.edit_admin_settings_repository_provider_path(provider), label: :label_details },
          { name: "deploy_targets", path: url_helpers.admin_settings_repository_provider_deploy_targets_path(provider),
            label: t("repositories.admin.deploy_targets.tab") }
        ]
      else
        []
      end
    end
  end
end
