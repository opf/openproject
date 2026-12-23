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
        include ::CustomFields::AdminRoutes

        def initialize(item:, new_item: nil)
          super(item)
          @new_item = new_item
        end

        def root
          @root ||= model.root? ? model : model.root
        end

        def items_addable?
          model.project_id.nil? && (model.root? || EnterpriseToken.allows_to?(:custom_field_hierarchies))
        end

        def new_item_path
          position = model.children.any? ? model.children.last.sort_order + 1 : 0

          new_child_custom_field_item_path(root.custom_field, model, position:)
        end

        def children
          list = model.children
          return list unless @new_item

          # Sort by sort order. But if there is a new item, sort it to be before the other
          # item that has the same sort order.
          list.sort { |a, b| [a.sort_order.to_i, a.id.to_i] <=> [b.sort_order.to_i, b.id.to_i] }
        end

        def item_header
          render(Primer::Beta::Breadcrumbs.new(data: { test_selector: "hierarchy-breadcrumbs" })) do |loaf|
            slices.each do |slice|
              loaf.with_item(href: slice[:href], target: nil) { slice[:label] }
            end
          end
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

        def branch(item)
          item.self_and_ancestors.reverse
        end

        def slices
          custom_field = root.custom_field

          branch(model).map do |item|
            if item.root?
              { href: custom_field_items_path(custom_field), label: custom_field.name }
            else
              { href: custom_field_item_path(custom_field, item), label: with_project_specific_label(item.label, item) }
            end
          end
        end
      end
    end
  end
end
