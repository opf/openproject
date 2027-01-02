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

class WorkPackages::SplitViewComponent < ApplicationComponent
  include OpPrimer::ComponentHelpers
  include OpTurbo::Streamable
  include CustomElementHelper

  def self.wrapper_key = :"work-package-details"

  def initialize(id:, base_route:, tab: "overview", aria_label: I18n.t("work_packages.split_view.work_package_details"))
    super

    @id = id
    @tab = tab
    @work_package = WorkPackage.visible.find_by_display_id(id)
    @base_route = base_route
    @aria_label = aria_label
  end

  def wrapper_uniq_by
    @id
  end
end
