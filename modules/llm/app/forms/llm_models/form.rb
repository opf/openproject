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

module LlmModels
  class Form < ApplicationForm
    include Redmine::I18n

    form do |f|
      # A refresh restores the identifier of a discovered model. Renaming one
      # entered by hand cascades; see LlmModels::UpdateService.
      if new_record? || (model.manual? && !LlmConnection.current.env_named_default?(model))
        f.text_field(
          name: :external_id,
          label: LlmModel.human_attribute_name(:external_id),
          caption: I18n.t("admin.llm_models.form.external_id_caption"),
          placeholder: "qwen3.6-35b-a3b",
          required: true,
          autocomplete: "off",
          input_width: :large,
          data: { test_selector: "llm-model--external-id" }
        )
      end

      f.text_field(
        name: :display_name,
        label: LlmModel.human_attribute_name(:display_name),
        caption: I18n.t("admin.llm_models.form.display_name_caption"),
        autocomplete: "off",
        input_width: :large,
        data: { test_selector: "llm-model--display-name" }
      )

      f.text_field(
        name: :admin_context_window,
        label: I18n.t("admin.llm_models.form.context_window"),
        caption: context_window_caption,
        inputmode: "numeric",
        autocomplete: "off",
        input_width: :medium,
        data: { test_selector: "llm-model--context-window" }
      )

      f.select_list(
        name: :model_type,
        label: I18n.t("admin.llm_models.form.model_type"),
        caption: model_type_caption,
        include_blank: false,
        input_width: :medium,
        data: {
          show_when_value_selected_target: "cause",
          target_name: "llm_model_type",
          test_selector: "llm-model--type"
        }
      ) do |select|
        select.option(value: "", label: I18n.t("admin.llm_models.form.model_type_unspecified")) if new_record?
        select.option(value: "chat", label: I18n.t("admin.llm_models.form.model_type_chat"))
        select.option(value: "embedding", label: I18n.t("admin.llm_models.form.model_type_embedding"))
      end

      f.group(
        hidden: model.model_type != :embedding,
        data: {
          show_when_value_selected_target: "effect",
          target_name: "llm_model_type",
          value: "embedding",
          test_selector: "llm-model--embedding-fields"
        }
      ) do |embedding|
        embedding.text_field(
          name: :embedding_vector_dimensions,
          label: LlmModel.human_attribute_name(:embedding_vector_dimensions),
          caption: dimensions_caption,
          inputmode: "numeric",
          autocomplete: "off",
          input_width: :medium,
          data: { test_selector: "llm-model--dimensions" }
        )

        Llm::Capabilities::EMBEDDING_PARAMETERS.each do |capability|
          capability_select(embedding, capability, caption: I18n.t("admin.llm_models.form.#{capability}_caption"))
        end
      end

      # An embedding model answers no chat request, so the capabilities that only
      # a chat model can have are not offered for one.
      f.group(
        hidden: model.model_type == :embedding,
        data: {
          show_when_value_selected_target: "effect",
          target_name: "llm_model_type",
          not_value: "embedding",
          test_selector: "llm-model--chat-capabilities"
        }
      ) do |chat|
        Llm::Capabilities::CHAT.each { |capability| capability_select(chat, capability) }
      end

      f.submit(
        name: :submit,
        label: new_record? ? I18n.t(:button_create) : I18n.t(:button_save),
        scheme: :primary,
        data: { test_selector: "llm-model--submit" }
      )
    end

    private

    def new_record? = model.new_record?

    def capability_select(group, capability, caption: nil)
      group.select_list(
        name: :"capability_#{capability}",
        label: Llm::Capabilities.label(capability),
        caption:,
        include_blank: false,
        input_width: :medium,
        data: { test_selector: "llm-model--capability-#{capability}" }
      ) do |select|
        select.option(value: "", label: inherited_state_label(capability))
        select.option(value: "supported", label: I18n.t("admin.llm_models.form.state_supported"))
        select.option(value: "unsupported", label: I18n.t("admin.llm_models.form.state_unsupported"))
      end
    end

    def model_type_caption
      link_translate("admin.llm_models.form.model_type_caption",
                     links: { docs_url: %i[embeddings_explanation] },
                     external: true)
    end

    def context_window_caption
      source = model.context_window_source

      if source.present? && source != :admin
        I18n.t("admin.llm_models.form.context_window_known",
               value: model.context_window,
               source: I18n.t("llm.context_window_sources.#{source}"))
      else
        I18n.t("admin.llm_models.form.context_window_caption")
      end
    end

    def dimensions_caption
      measured = model.verdict_for(:embeddings)&.dimensions

      if measured
        I18n.t("admin.llm_models.form.dimensions_known", value: measured)
      else
        I18n.t("admin.llm_models.form.dimensions_caption")
      end
    end

    # A verdict established by a probe or a registry is never loaded into the
    # field -- saving must not turn someone else's finding into the
    # administrator's assertion -- so the blank option names what applies while
    # nothing is asserted here.
    def inherited_state_label(capability)
      state = model.verdict_for(capability)&.then { |verdict| verdict.state unless verdict.source_admin? }

      I18n.t("admin.llm_models.form.state_inherited",
             state: I18n.t("llm.verdict_states.#{state || 'unknown'}"))
    end
  end
end
