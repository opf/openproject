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
  class TextAssistantDetailsComponent < ApplicationComponent
    include ApplicationHelper
    include OpPrimer::ComponentHelpers
    include OpTurbo::Streamable

    def self.wrapper_key(_object = nil) = "llm-text-assistant-details"

    def initialize(feature:, connection:, binding: nil, picked_provider_id: nil, settings_errors: {}, submitted_settings: {})
      super(feature)
      @feature = feature
      @connection = connection
      @binding = binding
      @picked_provider_id = picked_provider_id
      @settings_errors = settings_errors
      @submitted_settings = submitted_settings
    end

    def wrapper_uniq_by = feature.key

    # A model that failed to save is reported on the field, not as one the server stopped offering.
    def dangling? = binding.present? && !binding.changed? && binding.dangling?

    delegate :thinking_options, :temperature_options, to: :gateway

    private

    attr_reader :feature, :connection, :binding, :picked_provider_id, :settings_errors, :submitted_settings

    def gateway
      @gateway ||= AI::TextTransforms::Gateway.build
    end

    def wrapper_data
      {
        controller: "refresh-on-form-changes",
        "refresh-on-form-changes-turbo-stream-url-value": url_helpers.refresh_form_text_assistant_path
      }
    end

    def form_model
      binding || connection.feature_bindings.new(feature_key: feature.key.to_s)
    end

    def choice
      @choice ||= ModelChoice.new(binding&.llm_model_id, picked_provider_id)
    end

    def model_options
      return [] if choice.provider.nil?

      SelectableModelsQuery.new(choice.provider, feature, bound_model:).call
    end

    def bound_model
      LlmModel.find_by(id: binding&.llm_model_id_in_database)
    end

    def inherit_label
      if default_model
        I18n.t("admin.llm_feature_bindings.inherit_with_default", model: default_model.name_with_provider)
      else
        I18n.t("admin.llm_feature_bindings.inherit_without_default")
      end
    end

    def default_model
      connection.default_model_for(feature)
    end

    def form_url
      url_helpers.text_assistant_path
    end
  end
end
