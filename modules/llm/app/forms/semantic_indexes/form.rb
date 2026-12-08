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

module SemanticIndexes
  class Form < ApplicationForm
    def initialize(model_options:, locked: false, autofocus: true)
      super()
      @model_options = model_options
      @locked = locked
      @autofocus = autofocus
    end

    form do |f|
      f.text_field(
        name: :title,
        label: SemanticIndex.human_attribute_name(:title),
        required: true,
        autofocus:
      )

      f.text_area(
        name: :description,
        label: SemanticIndex.human_attribute_name(:description),
        rows: 3
      )

      f.hidden(name: :prefilled_from_model_id, value: selected_model_id) unless locked
      model_autocompleter(f)

      f.text_field(
        name: :context_token_length,
        type: :number,
        min: 1,
        label: SemanticIndex.human_attribute_name(:context_token_length),
        caption: I18n.t("admin.semantic_indexes.form.context_token_length_caption"),
        required: true,
        disabled: locked,
        input_width: :small
      )

      f.text_field(
        name: :embedding_vector_dimensions,
        type: :number,
        min: 1,
        label: SemanticIndex.human_attribute_name(:embedding_vector_dimensions),
        caption: I18n.t("admin.semantic_indexes.form.embedding_vector_dimensions_caption"),
        required: true,
        disabled: locked,
        input_width: :small
      )

      f.text_field(
        name: :batch_size,
        type: :number,
        min: 1,
        max: SemanticIndex::MAX_BATCH_SIZE,
        label: SemanticIndex.human_attribute_name(:batch_size),
        caption: I18n.t("admin.semantic_indexes.form.batch_size_caption"),
        required: true,
        input_width: :small
      )
    end

    private

    attr_reader :model_options, :locked, :autofocus

    def model_autocompleter(form)
      form.autocompleter(
        name: :llm_model_id,
        label: SemanticIndex.human_attribute_name(:llm_model_id),
        caption: I18n.t("admin.semantic_indexes.form.model_caption"),
        required: true,
        autocomplete_options: {
          decorated: true,
          disabled: model.indexing?,
          inputValue: selected_model_id,
          append_to: "##{LlmConnections::SemanticIndexes::DialogComponent::DIALOG_ID}",
          data: { test_selector: "llm-semantic-index--model" },
          **refresh_on_change
        }
      ) do |list|
        model_options.each do |option|
          list.option(label: option_label(option),
                      value: option.model.id,
                      selected: selected_model_id == option.model.id)
        end
      end
    end

    def selected_model_id = model.llm_model_id

    def refresh_on_change
      locked ? {} : { hiddenFieldAction: "change->refresh-on-form-changes#triggerTurboStream" }
    end

    def option_label(option)
      return option.model.name_with_provider if option.qualifies

      I18n.t("admin.semantic_indexes.form.option_unqualified", model: option.model.name_with_provider)
    end
  end
end
