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

module Projects
  module Settings
    module WorkPackages
      module Types
        class ListComponent < ApplicationComponent
          include OpPrimer::ComponentHelpers
          include OpTurbo::Streamable
          include WorkPackageTypes::VariantRoutes

          FRAME_ID = "project-types-list"

          def initialize(project:, query: nil, created_by_migration: false, expanded_type_id: nil)
            super()

            @project = project
            @query = query&.strip.presence
            @created_by_migration = created_by_migration
            @expanded_type_id = expanded_type_id
          end

          private

          attr_reader :project, :query, :created_by_migration, :expanded_type_id

          def migration_filter? = created_by_migration

          def active_project_types
            @active_project_types ||= project.project_types
                                             .includes(:variant, type: :color)
                                             .select { |project_type| matches_filters?(project_type) }
                                             .sort_by { |project_type| project_type.type.position }
          end

          def type_name_matches?(project_type)
            query.nil? || project_type.type.name.downcase.include?(query.downcase)
          end

          def matches_filters?(project_type)
            (!migration_filter? && type_name_matches?(project_type)) || selectable_variants(project_type).exists?
          end

          def manages_types?
            User.current.allowed_in_project?(:manage_types, project)
          end

          def base_variant(project_type) = project_type.type.default_variant

          def switch_targets(project_type)
            @switch_targets ||= {}
            @switch_targets[project_type.id] ||=
              TypeVariant.switch_targets(user: User.current, project:, source: project_type.variant)
                         .where.not(id: project_type.variant_id)
                         .ids
          end

          # The header offers the type's own configuration, so it offers nothing once the project
          # runs on it.
          def base_type_usable?(project_type)
            usable?(project_type, base_variant(project_type))
          end

          def selectable_variants(project_type)
            scope = project_type.type.variants.non_default_variants.available_in(project)
            scope = scope.with_name_like(query) unless type_name_matches?(project_type)
            scope = scope.created_by_migration if migration_filter?
            scope.in_display_order
          end

          def in_use?(project_type, variant)
            project_type.variant_id == variant.id
          end

          def base_type_in_use?(project_type)
            project_type.variant.default?
          end

          def filtered? = query.present? || migration_filter?

          def collapsed?(project_type)
            !filtered? && base_type_in_use?(project_type) && project_type.type.id != expanded_type_id
          end

          def empty_state_arguments
            if filtered?
              { title: t("types.index.filter_no_results"), icon: :search }
            else
              { title: t("projects.settings.types.empty_state.title"),
                description: t("projects.settings.types.empty_state.description"),
                icon: :rows }
            end
          end

          # Left out rather than shown as zero, so the badge never labels a type with nothing to
          # choose from.
          def variants_count(project_type)
            count = selectable_variants(project_type).size
            count if count.positive?
          end

          # Constant lookup in a compiled template does not walk the enclosing modules.
          def in_use_marker(label)
            render(InUseMarkerComponent.new(label:))
          end

          def variant_caption(variant)
            if owned_by_project?(variant)
              t("projects.settings.types.project_specific_variant")
            else
              t("projects.settings.types.variant_label")
            end
          end

          def owned_by_project?(variant)
            variant.project_id == project.id
          end

          def configurable?(variant)
            owned_by_project?(variant) && manageable?
          end

          def convertible?(variant)
            owned_by_project?(variant) && User.current.admin?
          end

          def manageable?
            User.current.allowed_in_project?(:manage_project_variants, project)
          end

          def project_variants_allowed?(type) = type.allow_project_variants?

          def variants_not_allowed_caption = t("projects.settings.types.variants_not_allowed")

          # Inactive rather than disabled: a disabled button takes neither hover nor focus, and the
          # reason would go with it.
          def disabled_add_variant_arguments(type)
            {
              id: "add-project-variant-#{type.id}",
              scheme: :invisible,
              inactive: true,
              pl: 0,
              aria: { disabled: true }
            }
          end

          def add_variant_path(type) = new_variant_creation_wizard_path(project, type)

          def edit_variant_path(variant) = variant_settings_path(project, variant)

          def delete_variant_path(variant)
            variant_path(project, variant,
                         query:,
                         created_by_migration: (WorkPackageTypes::MigrationFilterComponent::MIGRATED if migration_filter?))
          end

          def actionable?(project_type, variant)
            usable?(project_type, variant) || configurable?(variant)
          end

          def usable?(project_type, variant)
            switch_targets(project_type).include?(variant.id)
          end

          def variant_actions(menu, project_type, variant)
            use_action(menu, variant) if usable?(project_type, variant)
            return unless configurable?(variant)

            edit_action(menu, variant)
            convert_action(menu, variant) if convertible?(variant)
            menu.with_divider
            delete_action(menu, variant)
          end

          def edit_action(menu, variant)
            menu.with_item(label: t(:button_edit), href: edit_variant_path(variant)) do |entry|
              entry.with_leading_visual_icon(icon: :pencil)
            end
          end

          # Converting is a global operation, so it doesn't pass in_project_id
          def convert_action(menu, variant)
            menu.with_item(
              label: t("types.index.convert_to_global"),
              href: convert_to_global_dialog_type_variant_path(type_id: variant.type_id, id: variant.id),
              content_arguments: { data: { controller: "async-dialog" } }
            ) do |entry|
              entry.with_leading_visual_icon(icon: :"stack-check")
            end
          end

          def delete_action(menu, variant)
            menu.with_item(
              label: t(:button_delete),
              scheme: :danger,
              href: delete_variant_path(variant),
              form_arguments: { method: :delete }
            ) do |entry|
              entry.with_leading_visual_icon(icon: :trash)
            end
          end

          # The reader has already chosen on the row, so the dialog opens on that variant.
          def use_action(menu, variant)
            menu.with_item(
              label: t("projects.settings.types.use_in_project"),
              href: switch_path(variant),
              content_arguments: { data: { controller: "async-dialog" } }
            ) do |entry|
              entry.with_leading_visual_icon(icon: "check-circle")
            end
          end

          def add_variant_action(menu, type)
            return disabled_add_variant_action(menu) unless project_variants_allowed?(type)

            menu.with_item(label: t("projects.settings.types.add_variant"), href: add_variant_path(type)) do |item|
              item.with_leading_visual_icon(icon: :plus)
            end
          end

          def disabled_add_variant_action(menu)
            menu.with_item(label: t("projects.settings.types.add_variant"), disabled: true) do |item|
              item.with_leading_visual_icon(icon: :plus)
              item.with_tooltip(text: variants_not_allowed_caption)
            end
          end

          def type_actions?(project_type)
            manageable? || base_type_usable?(project_type) || manages_types?
          end

          def removal_set_apart?(project_type)
            manages_types? && (manageable? || base_type_usable?(project_type))
          end

          def switch_path(variant)
            new_project_settings_work_packages_type_switch_path(project, variant.type, target_id: variant.id)
          end

          def remove_path(type)
            project_settings_work_packages_type_path(project, type)
          end

          def remove_action(menu, type)
            menu.with_item(
              label: t("projects.settings.types.remove_from_project"),
              scheme: :danger,
              href: remove_path(type),
              form_arguments: { method: :delete }
            ) do |item|
              item.with_leading_visual_icon(icon: :trash)
            end
          end
        end
      end
    end
  end
end
