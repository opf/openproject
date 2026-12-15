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

module OpenProject::WorkPackages
  # @logical_path OpenProject/WorkPackages
  class SplitViewComponentPreview < ViewComponent::Preview
    # @display min_height 400px
    def default
      render(WorkPackages::SplitViewComponent.new(id: WorkPackage.visible.pick(:id), tab: "overview",
                                                  base_route: work_packages_path))
    end

    # @display min_height 400px
    # @param tab [Symbol] select [overview, activity, relations, watchers, files]
    # @param aria_label text
    def playground(tab: :overview, aria_label: I18n.t("work_packages.split_view.work_package_details"))
      render(WorkPackages::SplitViewComponent.new(id: WorkPackage.visible.pick(:id), tab: tab.to_s,
                                                  base_route: work_packages_path,
                                                  aria_label:))
    end
  end
end
