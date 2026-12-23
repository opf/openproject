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

module OpenProject
  module Common
    module SidebarNavList
      extend Primer::ClassNameHelper

      SELECTED_ID = :selected
      ITEM_SIZE = :large

      def self.build(heading:, **system_arguments)
        system_arguments = system_arguments.except(:tag, :role, :selected_item_id)
        system_arguments[:tag] = :div
        system_arguments[:role] = :group
        system_arguments[:classes] = class_names(
          system_arguments[:classes],
          "op-sidebar-nav-list"
        )

        Primer::Beta::NavList
          .new(selected_item_id: SELECTED_ID, **system_arguments)
          .tap { it.with_heading(title: heading, classes: "sr-only") }
      end

      # Never empty: with no selected_by_ids, NavList falls back to current_page? on the item's href.
      def self.selected_by_ids(selected)
        [selected ? SELECTED_ID : :unselected]
      end

      module ItemBuilder
        def add_sidebar_item(list, href:, selected:, label:, icon: nil, **arguments)
          list.with_item(href:, selected_by_ids: SidebarNavList.selected_by_ids(selected), truncate_label: :truncate,
                         size: ITEM_SIZE, **label.item_arguments, **arguments) do |item|
            item.with_leading_visual_icon(icon:) if icon.present?
            yield item if block_given?
            render(label)
          end
        end
      end
    end
  end
end
