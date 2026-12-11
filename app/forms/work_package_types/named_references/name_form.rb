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
  module NamedReferences
    class NameForm < ApplicationForm
      include Translatable
      include ActionView::RecordIdentifier

      def initialize(model_class:, copy_from_id: nil, ask_copy_source: true)
        super()

        @model_class = model_class
        @copy_from_id = copy_from_id
        @ask_copy_source = ask_copy_source
      end

      form do |name_form|
        name_form.text_field(name: :name,
                             label: reference_translate("form.name.label"),
                             caption: reference_translate("form.name.caption"),
                             required: true,
                             autofocus: true)

        name_form.text_area(name: :description,
                            rows: 3,
                            label: reference_translate("form.description.label"),
                            caption: reference_translate("form.description.caption"))

        default_status_select(name_form) if model.is_a?(::Workflow)

        next if model.persisted?

        if copy_from_id.present?
          name_form.hidden(name: :copy_from_id, value: copy_from_id)
          next
        end

        next if !ask_copy_source || copy_sources.empty?

        name_form.autocompleter(
          name: :copy_from_id,
          label: reference_translate("form.copy_from.label"),
          caption: reference_translate("form.copy_from.caption"),
          autocomplete_options: {
            placeholder: reference_translate("form.copy_from.placeholder"),
            decorated: true,
            multiple: false,
            focusDirectly: false,
            append_to: "##{NameFormComponent.dialog_id(model_class)}",
            data: { test_selector: "#{dom_class(model_class)}-copy-from" }
          }
        ) do |list|
          copy_sources.each { |source| list.option(value: source.id, label: source.name) }
        end
      end

      private

      attr_reader :model_class, :copy_from_id, :ask_copy_source

      def default_status_select(name_form)
        name_form.select_list(name: :default_status_id,
                              label: default_status_label,
                              label_arguments: { class: "d-inline-flex flex-items-center gap-1" },
                              caption: reference_translate("form.default_status.caption"),
                              required: true,
                              include_blank: model.new_record? && I18n.t(:actionview_instancetag_blank_option)) do |list|
          Status.all.reject(&:is_readonly?).each do |status|
            list.option(label: status.name, value: status.id, selected: status.id == model.default_status_id)
          end
        end
      end

      # The icon marks the default status in the transitions matrix, so pairing it with the
      # field's name teaches what it means.
      def default_status_label
        helpers.safe_join(
          [
            reference_translate("form.default_status.label"),
            helpers.render(Primer::Beta::Octicon.new(icon: Workflow::DEFAULT_STATUS_ICON, aria: { hidden: true }))
          ]
        )
      end

      def copy_sources
        @copy_sources ||= model_class.in_display_order.to_a
      end
    end
  end
end
