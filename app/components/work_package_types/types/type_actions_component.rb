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

module WorkPackageTypes
  module Types
    class TypeActionsComponent < ApplicationComponent
      include OpPrimer::ComponentHelpers
      include WorkPackageTypes::VariantRoutes

      def self.menu_id(type)
        "type-#{type.id}-action-menu"
      end

      def initialize(type:, page_args: {}, expanded_type_id: nil, filtered: false)
        super()

        @type = type
        @page_args = page_args
        @expanded_type_id = expanded_type_id
        @filtered = filtered
      end

      def menu_id
        self.class.menu_id(type)
      end

      private

      attr_reader :type, :page_args, :expanded_type_id, :filtered

      def type_actions(menu)
        configure_action(menu)
        default_action(menu) unless type.status_report?
        menu.with_divider

        add_variant_action(menu)
        compare_variants_action(menu) if comparable?
        duplicate_action(menu)

        if reorderable?
          menu.with_divider
          move_action(menu)
        end

        unless type.status_report?
          menu.with_divider
          delete_action(menu)
        end
      end

      def add_variant_action(menu)
        menu.with_item(label: t("types.index.add_variant_action"),
                       href: new_variant_creation_wizard_path(nil, type, back_url: types_path)) do |item|
          item.with_leading_visual_icon(icon: :plus)
        end
      end

      def comparable? = type.variants.non_default_variants.exists?

      def compare_variants_action(menu)
        menu.with_item(label: t("types.comparison.action"),
                       href: comparison_type_variants_path(type_id: type.id)) do |item|
          item.with_leading_visual_icon(icon: :"git-compare")
        end
      end

      def duplicate_action(menu)
        menu.with_item(
          label: t(:button_duplicate),
          href: duplicate_type_path(type),
          form_arguments: { method: :post }
        ) do |item|
          item.with_leading_visual_icon(icon: :duplicate)
        end
      end

      def configure_action(menu)
        menu.with_item(label: t(:button_configure), href: type_settings_path(type_id: type.id)) do |item|
          item.with_leading_visual_icon(icon: :gear)
        end
      end

      # The flag lives on the configuration a project applies the type through, and this menu
      # acts on the type as a whole, so it toggles the base variant.
      def default_variant
        type.default_variant
      end

      def default_action(menu)
        if default_variant.enabled_in_new_projects?
          remove_default_action(menu)
        else
          make_default_action(menu)
        end
      end

      def make_default_action(menu)
        menu.with_item(
          label: t("types.index.make_default"),
          href: make_default_type_variant_path(type_id: type.id, id: default_variant.id),
          form_arguments: { method: :post }
        ) do |item|
          item.with_leading_visual_icon(icon: :"check-circle")
        end
      end

      def remove_default_action(menu)
        menu.with_item(
          label: t("types.index.remove_default"),
          href: remove_default_type_variant_path(type_id: type.id, id: default_variant.id),
          form_arguments: { method: :post }
        ) do |item|
          item.with_leading_visual_icon(icon: :"circle-slash")
        end
      end

      def delete_action(menu)
        menu.with_item(
          label: t(:button_delete),
          scheme: :danger,
          href: deletion_dialog_type_path(type),
          content_arguments: { data: { controller: "async-dialog" } }
        ) do |item|
          item.with_leading_visual_icon(icon: :trash)
        end
      end

      def reorderable?
        !filtered && !(type.first? && type.last?)
      end

      def move_action(menu)
        menu.with_item(
          component_klass: Primer::Alpha::ActionMenu::SubMenuItem,
          label: t(:button_move),
          select_variant: :none
        ) do |submenu|
          submenu.with_leading_visual_icon(icon: :"op-arrow-in")

          unless type.first?
            move_item(submenu, :highest, t(:label_sort_highest), "move-to-top")
            move_item(submenu, :higher, t(:label_sort_higher), "chevron-up")
          end

          unless type.last?
            move_item(submenu, :lower, t(:label_sort_lower), "chevron-down")
            move_item(submenu, :lowest, t(:label_sort_lowest), "move-to-bottom")
          end
        end
      end

      def move_item(submenu, move_to, label, icon)
        submenu.with_item(
          label:,
          tag: :button,
          href: move_type_path(type, **page_args, expand: expanded_type_id),
          form_arguments: { method: :put, inputs: [{ name: "move_to", value: move_to.to_s }] }
        ) do |item|
          item.with_leading_visual_icon(icon:)
        end
      end
    end
  end
end
