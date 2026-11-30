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
    class MainMenuComponent < ApplicationComponent
      def initialize(entries:, project:, current_menu_item:)
        super()
        @entries = entries
        @project = project
        @current_menu_item = current_menu_item
      end

      def render?
        entries.any?
      end

      private

      attr_reader :entries, :project

      def root_arguments
        {
          flex: 1,
          hidden: !first_level?,
          data: { menus__main_target: "root" }
        }
      end

      def panel_arguments(entry)
        {
          hidden: !panel_open?(entry),
          data: { menus__main_target: "panel", name: entry.name }
        }
      end

      def selected_item_id
        @current_menu_item.to_s.delete_prefix("no-menu-item-").presence&.to_sym
      end

      def parents
        @parents ||= link_entries.select { it.children.any? }
      end

      def partial_entries
        partitioned_entries.first
      end

      def link_entries
        partitioned_entries.last
      end

      def partitioned_entries
        @partitioned_entries ||= entries.partition(&:partial?)
      end

      def open_panel
        return @open_panel if defined?(@open_panel)

        @open_panel = parents.find do |entry|
          entry.name == selected_item_id || entry.descendant_names.include?(selected_item_id)
        end
      end

      def first_level?
        open_panel.nil?
      end

      def panel_open?(entry)
        open_panel == entry
      end
    end
  end
end
