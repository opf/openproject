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

module CustomFields
  module ProjectSpecificValues
    class ValueForm < ApplicationForm
      INDENTATION = "  "

      form do |f|
        if base_errors.any?
          f.html_content do
            render(Primer::Alpha::Banner.new(scheme: :danger)) { base_errors.to_sentence }
          end
        end

        f.text_field(
          name: :label,
          label: I18n.t("custom_fields.admin.projects.value_dialog.name"),
          caption: helpers.t("custom_fields.admin.projects.value_dialog.name_caption_html", project: @project.name),
          value: @values[:label],
          required: true,
          autofocus: true,
          autocomplete: "off",
          validation_message: validation_message_for(:label)
        )

        if @custom_field.list?
          f.text_field(
            name: :short,
            label: I18n.t("custom_fields.admin.items.placeholder.short"),
            caption: I18n.t("custom_fields.admin.projects.value_dialog.short_caption"),
            value: @values[:short],
            validation_message: validation_message_for(:short)
          )
        end

        if @custom_field.field_format_weighted_item_list?
          f.text_field(
            name: :weight,
            label: I18n.t("custom_fields.admin.items.placeholder.weight"),
            caption: I18n.t("custom_fields.admin.projects.value_dialog.weight_caption"),
            type: :number,
            step: :any,
            value: @values[:weight],
            required: true,
            validation_message: validation_message_for(:weight)
          )
        end

        if @value.nil? && @custom_field.hierarchical_list?
          if EnterpriseToken.allows_to?(:custom_field_hierarchies)
            f.select_list(
              name: :parent_id,
              label: I18n.t("custom_fields.admin.projects.value_dialog.parent"),
              validation_message: validation_message_for(:parent_id)
            ) do |list|
              parent_options.each do |label, id|
                list.option(label:, value: id, selected: id.to_s == selected_parent_id.to_s)
              end
            end
          else
            f.hidden(name: :parent_id, value: @custom_field.hierarchy_root.id)
          end
        end
      end

      def initialize(custom_field:, project:, value: nil, values: {}, errors: {})
        super()

        @custom_field = custom_field
        @project = project
        @value = value
        @values = values
        @errors = errors
      end

      private

      def parent_options
        top_level = [I18n.t("custom_fields.admin.projects.value_dialog.top_level"), @custom_field.hierarchy_root.id]

        [top_level, *item_options]
      end

      def item_options
        depths = { @custom_field.hierarchy_root.id => -1 }

        parent_items.filter_map do |item|
          depths[item.id] = depths.fetch(item.parent_id) + 1
          ["#{INDENTATION * depths[item.id]}#{item.label}", item.id] if selectable_parent?(item)
        end
      end

      def selectable_parent?(item)
        @custom_field.values_toggleable_by?(User.current, @project) || @custom_field.usable_value_id?(@project, item.id)
      end

      def selected_parent_id
        @values[:parent_id].presence || @custom_field.hierarchy_root.id
      end

      def parent_items
        @custom_field.hierarchy_root.descendants_preordered.where(project_id: [nil, @project.id])
      end

      def validation_message_for(attribute)
        @errors.fetch(attribute, []).to_sentence.presence
      end

      def base_errors
        @errors.except(:label, :parent_id, :short, :weight).values.flatten
      end
    end
  end
end
