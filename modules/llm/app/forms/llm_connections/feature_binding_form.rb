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
  class FeatureBindingForm < ApplicationForm
    include ModelChoiceFields

    # Primer::Forms::Base.new assigns the builder itself and calls this with the
    # remaining keywords, so the builder must not appear in the signature.
    def initialize(choice:, options:, inherit_label:, feature_key:, models_left_out: false,
                   thinking_options: nil, temperature_options: nil, settings_errors: {}, submitted_settings: {},
                   model_caption: nil, model_required: false, input_width: nil)
      super()
      @choice = choice
      @model_options = options
      @inherit_label = inherit_label
      @feature_key = feature_key
      @models_left_out = models_left_out
      @thinking_options = thinking_options
      @temperature_options = temperature_options
      @settings_errors = settings_errors
      @submitted_settings = submitted_settings
      @model_caption_text = model_caption
      @model_required = model_required
      @input_width = input_width
    end

    form do |f|
      provider_autocompleter(f,
                             name: :provider_id,
                             label: InferenceProvider.model_name.human,
                             provider: choice.provider,
                             blank_label: inherit_label,
                             required: model_required,
                             input_width:,
                             validation_message: (model_validation_message unless choice.provider),
                             data: { test_selector: "llm-feature-binding--provider-#{feature_key}" })

      model_autocompleter(f) if choice.provider
      f.hidden(name: :llm_model_id, value: "") unless choice.provider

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

    attr_reader :choice, :model_options, :inherit_label, :feature_key, :models_left_out, :thinking_options,
                :temperature_options, :settings_errors, :submitted_settings, :model_caption_text, :model_required,
                :input_width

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

    def temperature_max
      return if temperature_options.max.nil?

      stored = Float(Setting.ai_text_assistant_temperature.presence, exception: false)

      [temperature_options.max, stored].compact.max
    end

    def temperature_caption
      key = { free_text: "caption_free_text", unsupported: "unsupported", unavailable: "unavailable" }
              .fetch(temperature_options.kind, "caption")
      key = "muted_by_thinking" if temperature_options.muted_by_thinking

      I18n.t(key, scope: "admin.llm_feature_bindings.form.temperature")
    end

    def model_autocompleter(form)
      choice_autocompleter(form,
                           name: :llm_model_id,
                           label: LlmFeatureBinding.human_attribute_name(:llm_model_id),
                           caption: model_caption,
                           validation_message: model_validation_message,
                           required: model_required,
                           input_width:,
                           options: model_options.map { |option| [option_label(option), option.model] },
                           selected: choice.model,
                           blank_label: inherit_label,
                           focusDirectly: choice.awaiting_model?,
                           data: { test_selector: "llm-feature-binding--model-#{feature_key}" })
    end

    def model_validation_message
      [*model.errors.messages_for(:llm_model_id), settings_errors[:llm_model_id]].compact.to_sentence.presence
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

    def shown_thinking
      thinking_values.include?(stored_thinking) ? stored_thinking : thinking_values.first
    end

    def thinking_values
      thinking_options.kind == :select ? thinking_options.choices : [Llm::ThinkingControl::NONE]
    end

    def thinking_label(value)
      key = { "" => "model_default", Llm::ThinkingControl::NONE => "off" }.fetch(value, value)

      I18n.t(key, scope: "admin.llm_feature_bindings.form.thinking_levels", default: value.humanize)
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
      return option.model.name if option.qualifies

      I18n.t("admin.llm_feature_bindings.option_unqualified", model: option.model.name)
    end
  end
end
