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

module Backlogs
  class SprintBoardItemComponent < OpPrimer::BorderBoxListComponent::WorkPackageItem
    private

    def build_card
      WorkPackageCardComponent.new(work_package:, project:, **card_arguments).tap do |card|
        card.with_menu { |menu| menu_items(menu) }
      end
    end

    def menu_items(menu)
      menu_item_arguments.each do |icon, arguments|
        menu.with_item(**arguments) { |item| item.with_leading_visual_icon(icon:) }
      end
    end

    def menu_item_arguments
      {
        "op-view-split": { label: t(:"js.button_open_details"), disabled: true },
        "op-view-fullscreen": {
          label: t(:"js.button_open_fullscreen"),
          tag: :a,
          href: url_helpers.work_package_path(work_package),
          content_arguments: { data: { turbo_frame: "_top" } }
        },
        paste: {
          label: t(:button_copy_link_to_clipboard),
          tag: :"clipboard-copy",
          content_arguments: { value: url_helpers.work_package_url(work_package) }
        },
        hash: {
          label: t("backlogs.work_package_card_menu_component.action_menu.copy_work_package_id"),
          tag: :"clipboard-copy",
          content_arguments: { value: work_package.display_id }
        }
      }
    end

    def card_arguments
      { classes: "Box-card", link_subject: true, link_parent: true }
    end
  end
end
