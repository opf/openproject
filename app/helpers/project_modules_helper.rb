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

module ProjectModulesHelper
  include Redmine::I18n

  ##
  # Returns the localized name of a project module, humanized for modules a plugin
  # registered without a translation.
  #
  # @param name [String | Symbol] the registered module name
  # @return [String] the localized name.
  def project_module_label(name)
    l_or_humanize(name, prefix: "project_module_")
  end

  def project_module_upsell?(name)
    feature = OpenProject::AccessControl.module_enterprise_feature?(name.to_sym)

    feature.present? && !EnterpriseToken.allows_to?(feature)
  end
end
