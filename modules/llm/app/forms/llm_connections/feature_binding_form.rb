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

module LlmConnections
  # The model select for one registered feature.
  class FeatureBindingForm < ApplicationForm
    # Primer::Forms::Base.new assigns the builder itself and calls this with the
    # remaining keywords, so the builder must not appear in the signature.
    def initialize(options:, inherit_label:, feature_key:, selected_model_id: nil, models_left_out: false,
                   thinking_options: nil, temperature_options: nil, settings_errors: {}, submitted_settings: {},
                   model_caption: nil, return_to: nil, model_required: false)
      super()
      @selected_model_id = selected_model_id
      @model_options = options
      @inherit_label = inherit_label
      @feature_key = feature_key
      @models_left_out = models_left_out
      @thinking_options = thinking_options
      @temperature_options = temperature_options
      @settings_errors = settings_errors
      @submitted_settings = submitted_settings
      @model_caption_text = model_caption
      @return_to = return_to
      @model_required = model_required
    end

    form do |f|
      f.autocompleter(
        name: :model_id,
        label: LlmFeatureBinding.human_attribute_name(:model_id),
        caption: model_caption,
        validation_message: model_validation_message,
        required: model_required,
        autocomplete_options: {
          decorated: true,
          inputValue: selected_model_id,
          placeholder: inherit_label
        },
        data: { test_selector: "llm-feature-binding--model-#{feature_key}" }
      ) do |list|
        list.option(label: inherit_label, value: "", selected: selected_model_id.blank?)

        model_options.each do |option|
          list.option(label: option_label(option),
                      value: option.model_id,
                      selected: selected_model_id == option.model_id)
        end
      end

      f.hidden(name: :return_to, value: return_to, scope_name_to_model: false) if return_to

      thinking_field(f) if thinking_options
      temperature_field(f) if temperature_options

      f.submit(
        name: :submit,
        label: I18n.t(:button_save),
        scheme: :secondary,
        data: { test_selector: "llm-feature-binding--submit-#{feature_key}" }
      )
    end

    private

    attr_reader :model_options, :inherit_label, :feature_key, :selected_model_id, :models_left_out, :thinking_options,
                :temperature_options, :settings_errors, :submitted_settings, :model_caption_text, :return_to,
                :model_required

    def temperature_field(form)
      form.text_field(
        name: :ai_text_assistant_temperature,
        label: I18n.t(:setting_ai_text_assistant_temperature),
        value: submitted_settings.fetch(:ai_text_assistant_temperature) { Setting.ai_text_assistant_temperature },
        type: :number,
        step: "any",
        min: temperature_options.min,
        max: temperature_max,
        input_width: :xlarge,
        caption: temperature_caption,
        disabled: !temperature_editable?,
        validation_message: settings_errors[:ai_text_assistant_temperature],
        data: { test_selector: "llm-feature-binding--temperature" }
      )
    end

    def temperature_editable?
      temperature_options.kind.in?(%i[range free_text]) && Setting.ai_text_assistant_temperature_writable?
    end

    # A stored default above the bound of the current provider stays saveable, as it is only validated when it changes.
    def temperature_max
      return if temperature_options.max.nil?

      stored = Float(Setting.ai_text_assistant_temperature.presence, exception: false)

      [temperature_options.max, stored].compact.max
    end

    def temperature_caption
      key = { free_text: "caption_free_text", unsupported: "unsupported", unavailable: "unavailable" }
              .fetch(temperature_options.kind, "caption")

      I18n.t(key, scope: "admin.llm_feature_bindings.form.temperature")
    end

    def model_validation_message
      [*model.errors.messages_for(:model_id), settings_errors[:model_id]].compact.to_sentence.presence
    end

    def thinking_field(form)
      if thinking_options.kind == :free_text
        form.text_field(name: :ai_text_assistant_thinking, value: stored_thinking, **thinking_arguments)
      else
        form.select_list(name: :ai_text_assistant_thinking, **thinking_arguments) do |list|
          thinking_values.each do |value|
            list.option(value:, label: thinking_label(value), selected: value == shown_thinking)
          end
        end
      end
    end

    def thinking_arguments
      {
        label: I18n.t(:setting_ai_text_assistant_thinking),
        caption: thinking_caption,
        input_width: :xlarge,
        disabled: !thinking_editable?,
        validation_message: settings_errors[:ai_text_assistant_thinking],
        data: { test_selector: "llm-feature-binding--thinking" }
      }
    end

    def thinking_editable?
      thinking_options.kind.in?(%i[select free_text]) && Setting.ai_text_assistant_thinking_writable?
    end

    def stored_thinking
      submitted_settings.fetch(:ai_text_assistant_thinking) { Setting.ai_text_assistant_thinking }.to_s
    end

    # A stored value the model does not offer is applied as off, so the select shows off.
    def shown_thinking
      thinking_values.include?(stored_thinking) ? stored_thinking : ""
    end

    def thinking_values
      thinking_options.kind == :select ? thinking_options.choices : [""]
    end

    def thinking_label(value)
      I18n.t(value.presence || "off", scope: "admin.llm_feature_bindings.form.thinking_levels", default: value.humanize)
    end

    def thinking_caption
      key = { free_text: "caption_free_text", unsupported: "unsupported", unavailable: "unavailable" }
              .fetch(thinking_options.kind, "caption")

      I18n.t(key, scope: "admin.llm_feature_bindings.form.thinking")
    end

    # Says why only a few of the stored models are on offer.
    def model_caption
      ruled_out = I18n.t("admin.llm_feature_bindings.form.model_caption_ruled_out") if models_left_out

      [model_caption_text, ruled_out].compact.join(" ").presence
    end

    # The bound model stays choosable once it no longer qualifies, so that saving
    # the form again does not blank the binding. The label says what changed.
    def option_label(option)
      return option.name if option.qualifies

      I18n.t("admin.llm_feature_bindings.option_unqualified", model: option.name)
    end
  end
end
