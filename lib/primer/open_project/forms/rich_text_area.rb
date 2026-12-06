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

module Primer
  module OpenProject
    module Forms
      # :nodoc:
      class RichTextArea < Primer::Forms::BaseComponent
        EDITOR_INPUTS = %i[
          text_area_id preview_context macros remove_plugins additional_toolbar_items resource
          turbo_mode editor_type show_attachments primerized storage_key
        ].freeze

        delegate :builder, :form, to: :@input

        def initialize(input:, rich_text_options:, wrapper_data_attributes: {}, wrapper_classes: nil)
          super()
          @input = input
          @wrapper_data_attributes = wrapper_data_attributes
          @wrapper_classes = wrapper_classes
          @rich_text_data = rich_text_options.delete(:data) { {} }
          @rich_text_data[:"test-selector"] ||= "augmented-text-area-#{@input.name}"
          @rich_text_options = rich_text_options
          @text_area_id =
            if @input.id
              [builder.options[:namespace], @input.id].compact.join("_")
            else
              builder.field_id(@input.name)
            end
        end

        private

        def editor_tag
          CustomElementHelper::TagBuilder.new(@view_context).opce_ckeditor_augmented_textarea(
            **editor_inputs,
            class: @input.classes,
            data: @rich_text_data
          )
        end

        def editor_inputs
          options = @rich_text_options.to_h.transform_keys { |key| key.to_s.underscore.to_sym }.slice(*EDITOR_INPUTS)
          inputs = { text_area_id: @text_area_id, macros: false, turbo_mode: true }.merge(options)
          inputs[:resource] = inputs[:resource]&.to_json
          inputs
        end
      end
    end
  end
end
