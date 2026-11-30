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

module InferenceProviders
  # The fields describing a provider, for every form that creates one.
  module FormFields
    private

    def provider_fields(form, autofocus:)
      form.text_field(
        name: :title,
        label: InferenceProvider.human_attribute_name(:title),
        caption: I18n.t("admin.inference_providers.form.title_caption"),
        autofocus:
      )

      server_fields(form)

      form.text_field(
        name: :api_key,
        label: InferenceProvider.human_attribute_name(:api_key),
        caption: api_key_caption,
        placeholder: api_key_placeholder,
        # Rendered empty every time, like Rails' password_field with
        # render_value: false. A typed key must not come back in the HTML of a
        # failed save: proxies, APM agents and HAR captures keep response
        # bodies, and filter_parameters does not reach them. After a failed
        # save the caption asks for the key again.
        value: nil,
        type: :password,
        autocomplete: "off",
        data: { "llm--connection-form-target": "secretInput" }
      )
    end

    def server_fields(form)
      form.html_content { server_descriptions }

      form.select_list(
        name: :api_format,
        label: InferenceProvider.human_attribute_name(:api_format),
        caption: I18n.t("admin.inference_providers.form.api_format_caption"),
        include_blank: false,
        data: { target_name: "inference_provider_api_format", show_when_value_selected_target: "cause" }
      ) do |select|
        supported_formats.each do |format|
          select.option(value: format, label: api_format_label(format))
        end
      end

      form.text_field(
        name: :base_url,
        label: InferenceProvider.human_attribute_name(:base_url),
        caption: I18n.t("admin.inference_providers.form.base_url_caption"),
        placeholder: "https://example.com/v1",
        required: true,
        type: :url
      )
    end

    # Only formats a request can actually be sent in. The contract rejects the
    # rest as a backstop, but they should not be offered in the first place.
    def supported_formats
      Llm::Adapters::FORMATS.select { |format| Llm::Session.supports?(format) }
    end

    def api_format_label(format)
      I18n.t("llm.api_formats.#{format}")
    end

    def server_descriptions
      helpers.safe_join(
        supported_formats.map do |format|
          render(
            Primer::Beta::Text.new(
              tag: :p,
              color: :muted,
              hidden: format != model.api_format,
              data: {
                target_name: "inference_provider_api_format",
                show_when_value_selected_target: "effect",
                value: format
              }
            )
          ) { I18n.t("admin.inference_providers.form.server_description", api_format: api_format_label(format)) }
        end
      )
    end

    def api_key_caption
      return I18n.t("admin.inference_providers.form.api_key_caption_discarded") if model.api_key_changed?

      I18n.t("admin.inference_providers.form.api_key_caption#{'_stored' if model.api_key_stored?}")
    end

    def api_key_placeholder
      I18n.t("admin.inference_providers.form.api_key_placeholder_stored") if model.api_key_stored?
    end
  end
end
