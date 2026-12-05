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

module ITSM
  class ServiceManagementTabController < WorkPackageTypes::BaseTabController
    guard_feature_flag :service_portal

    current_menu_item [:edit, :update, :toggle] do
      :types
    end

    def edit
      @configuration = PortalConfiguration.for(@variant)
    end

    def update
      field_settings = params.expect(portal_configuration: PortalConfiguration.attribute_names - ["enabled"])
      @variant.with_lock do
        configuration = PortalConfiguration.for(@variant)
        configuration.assign_attributes(field_settings)
        @variant.update!(itsm_portal_configuration: configuration.settings_for(@variant))
      end

      redirect_to edit_variant_service_management_path(variant_scope_project, @variant),
                  notice: t(:notice_successful_update), status: :see_other
    end

    def toggle
      enabled = params.expect(:value)
      return head :unprocessable_content unless %w[0 1].include?(enabled)

      @variant.with_lock do
        configuration = PortalConfiguration.for(@variant)
        if configuration.inherit_settings
          head :unprocessable_content
        else
          configuration.enabled = enabled
          @variant.update!(itsm_portal_configuration: configuration.settings_for(@variant))
          head :no_content
        end
      end
    end
  end
end
