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
  # One feature's row on the model assignment page.
  class FeatureBindingComponent < ApplicationComponent
    include ApplicationHelper
    include OpPrimer::ComponentHelpers
    include OpTurbo::Streamable

    def self.wrapper_key(_object = nil) = "llm-feature-binding"

    def initialize(feature:, connection:, binding: nil, settings_errors: {}, submitted_settings: {})
      super(feature)
      @feature = feature
      @connection = connection
      @binding = binding
      @settings_errors = settings_errors
      @submitted_settings = submitted_settings
    end

    def wrapper_uniq_by = feature.key

    # The record the select binds to. A feature without a stored binding still
    # needs one so the form has a model_id to read.
    def form_model
      binding || connection.feature_bindings.new(feature_key: feature.key.to_s)
    end

    # Not named +options+: ApplicationComponent already owns that name and
    # initializes it to an empty hash, which silently swallowed the memoisation.
    def model_options
      @model_options ||= selectable_models.call
    end

    def models_left_out? = feature.chat? && selectable_models.models_left_out?

    def inherit_label
      if default_model
        I18n.t("admin.llm_feature_bindings.inherit_with_default", model: default_model.name)
      else
        I18n.t("admin.llm_feature_bindings.inherit_without_default")
      end
    end

    def caption
      if linkable_caption?
        helpers.link_translate("#{feature.i18n_scope}.caption_with_link",
                               links: { text_actions_url: helpers.admin_text_actions_path })
      else
        feature.caption
      end
    end

    # A model that failed to save is reported on the field, not as one the server stopped offering.
    def dangling? = binding.present? && !binding.changed? && binding.dangling?

    # The settings of the text assistant, shown with its model while the text assistant is available.
    def thinking_options
      text_assistant_gateway&.thinking_options
    end

    def temperature_options
      text_assistant_gateway&.temperature_options
    end

    private

    def text_assistant_gateway
      return unless text_assistant?

      @text_assistant_gateway ||= AI::TextTransforms::Gateway.build
    end

    def text_assistant?
      feature.key == :description_assistant &&
        OpenProject::FeatureDecisions.ai_text_actions_active? &&
        EnterpriseToken.allows_to?(:text_assistant)
    end

    def linkable_caption?
      feature.key == :description_assistant && OpenProject::FeatureDecisions.ai_text_actions_active?
    end

    attr_reader :feature, :connection, :binding, :settings_errors, :submitted_settings

    def selectable_models
      @selectable_models ||= SelectableModelsQuery.new(connection, feature, bound_model_id: binding&.model_id)
    end

    def default_model
      connection.default_model_for(feature)
    end

    def form_url
      url_helpers.llm_feature_binding_path(feature.key)
    end
  end
end
