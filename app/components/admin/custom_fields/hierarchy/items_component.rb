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

module Admin
  module CustomFields
    module Hierarchy
      class ItemsComponent < ApplicationComponent
        include OpTurbo::Streamable
        include OpPrimer::ComponentHelpers
        include CustomFieldHierarchyTreeViewHelper

        def initialize(item:, new_item: nil)
          super(item)
          @new_item = new_item
        end

        def root
          @root ||= model.root? ? model : model.root
        end

        def items_addable?
          model.project_id.nil?
        end

        def new_item_path
          position = model.children.any? ? model.children.last.sort_order + 1 : 0
          custom_field_id = root.custom_field_id

          if project_custom_field_context?
            new_child_admin_settings_project_custom_field_item_path(custom_field_id, model, position:)
          else
            new_child_custom_field_item_path(custom_field_id, model, position:)
          end
        end

        def children
          list = model.children
          return list unless @new_item

          # Sort by sort order. But if there is a new item, sort it to be before the other
          # item that has the same sort order.
          list.sort { |a, b| [a.sort_order.to_i, a.id.to_i] <=> [b.sort_order.to_i, b.id.to_i] }
        end

        def blank_icon
          model.root? ? "list-ordered" : "op-arrow-in"
        end

        def blank_header_text
          if model.root?
            "custom_fields.admin.items.blankslate.root.title"
          else
            "custom_fields.admin.items.blankslate.item.title"
          end
        end

        def blank_description_text
          if model.root?
            I18n.t("custom_fields.admin.items.blankslate.root.description")
          elsif model.project
            # TODO: link to the project administration page for managing custom field values once it exists
            helpers.link_translate("custom_fields.admin.items.blankslate.project_item.description",
                                   i18n_args: { project: model.project.name },
                                   links: { project_administration: "#" },
                                   external: false)
          else
            I18n.t("custom_fields.admin.items.blankslate.item.description")
          end
        end

        private

        def wrapper_data_attributes
          {
            turbo_action: :advance,
            controller: "sortable-lists",
            sortable_lists_move_url_template_value: drop_url_template,
            sortable_lists_sortable_lists__list_outlet: "##{wrapper_key} [data-controller~='sortable-lists--list']",
            sortable_lists_sortable_lists__item_outlet: "##{wrapper_key} [data-controller~='sortable-lists--item']"
          }
        end

        # Built from the route helper with a sentinel so relative-URL-root
        # installations keep working; {id} is expanded client-side.
        def drop_url_template
          id_placeholder = "__id__"
          path = if project_custom_field_context?
                   drop_admin_settings_project_custom_field_item_path(root.custom_field_id, id_placeholder)
                 else
                   drop_custom_field_item_path(root.custom_field_id, id_placeholder)
                 end

          path.sub(id_placeholder, "{id}")
        end

        def list_data
          {
            controller: "sortable-lists--list",
            sortable_lists__list_type_value: CustomField::Hierarchy::Item::SORTABLE_LIST_TYPE,
            sortable_lists__list_id_value: model.id,
            sortable_lists__list_accepted_type_value: CustomField::Hierarchy::Item::SORTABLE_LIST_TYPE,
            sortable_lists__list_name_value: list_title,
            sortable_lists__list_drop_position_value: "start"
          }
        end

        def item_data(item)
          return {} if item.new_record?

          {
            controller: "sortable-lists--item",
            sortable_lists__item_id_value: item.id,
            sortable_lists__item_type_value: CustomField::Hierarchy::Item::SORTABLE_LIST_TYPE,
            sortable_lists__item_label_value: item.label
          }
        end

        def list_title
          model.root? ? root.custom_field.name : model.label
        end

        def blank_action_arguments
          return {} unless items_addable?

          {
            action_label: I18n.t(:label_value),
            action_icon: :plus,
            action_arguments: { href: new_item_path }
          }
        end

        def project_custom_field_context?
          root.custom_field.is_a?(ProjectCustomField)
        end

        def branch(item)
          item.self_and_ancestors.reverse
        end

        def slices # rubocop:disable Metrics/AbcSize
          custom_field = root.custom_field

          branch(model).map do |item|
            if project_custom_field_context?
              if item.root?
                { href: admin_settings_project_custom_field_items_path(custom_field.id), label: custom_field.name }
              else
                {
                  href: admin_settings_project_custom_field_item_path(custom_field.id, item),
                  label: with_project_specific_label(item.label, item)
                }
              end
            elsif item.root?
              { href: custom_field_items_path(custom_field.id), label: custom_field.name }
            else
              { href: custom_field_item_path(custom_field.id, item), label: with_project_specific_label(item.label, item) }
            end
          end
        end
      end
    end
  end
end
