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

module Admin
  # Assigns a model to each registered AI feature.
  class LlmFeatureBindingsController < ApplicationController
    include OpTurbo::ComponentStream

    layout "admin"
    menu_item :llm_connection

    SETTINGS = %i[ai_text_assistant_thinking ai_text_assistant_temperature].freeze
    CHECKS = { ai_text_assistant_thinking: :thinking_error, ai_text_assistant_temperature: :temperature_error }.freeze

    before_action :require_feature
    before_action :require_admin
    before_action :set_connection
    before_action :require_enabled_connection

    def index
      @features = OpenProject::Llm::Features.on_configuration_tab
      return redirect_to llm_connection_path, status: :see_other if @features.empty?

      @bindings = bindings_by_feature_key
    end

    def update
      feature = OpenProject::Llm::Features[params[:id]]
      binding = binding_for(feature)
      model_changed = assign_model(binding)
      return render_errors(feature, binding) unless binding.save

      verdict = probe_capabilities(feature, binding)
      errors = settings_errors(feature, model_changed:)
      return render_errors(feature, binding, errors) if errors.any?

      confirm_assignment(feature, verdict)
      redirect_to return_path(feature), status: :see_other
    rescue OpenProject::Llm::UnknownFeature
      render_404
    end

    private

    def text_assistant?(feature) = feature.key == :description_assistant

    def return_path(feature)
      text_assistant?(feature) ? admin_text_actions_path : llm_feature_bindings_path
    end

    def set_connection
      @connection = LlmConnection.active_connection
    end

    def require_enabled_connection
      return if Setting.llm_features_enabled? && @connection.configured?

      flash[:notice] = t("admin.llm_connections.disabled_notice")
      redirect_to llm_connection_path, status: :see_other
    end

    # The flag gates the endpoints, not only the menu entry: an unfinished page
    # must not accept writes just because somebody knows the URL.
    def require_feature
      render_404 unless OpenProject::FeatureDecisions.llm_connection_active?
    end

    def bindings_by_feature_key
      @connection.feature_bindings.index_by(&:feature_key)
    end

    def binding_for(feature)
      @connection.feature_bindings.find_or_initialize_by(feature_key: feature.key.to_s)
    end

    # Whether the model the feature resolves to changes.
    def assign_model(binding)
      previous_model_id = binding.resolved_model_id
      binding.model_id = binding_params[:model_id].presence
      binding.resolved_model_id != previous_model_id
    end

    # Runs after the model is saved, so the settings are checked against the model they will be used with.
    # The contract tests changed values only, so after a model change the unchanged ones are tested here,
    # before anything is saved.
    def settings_errors(feature, model_changed:)
      settings = submitted_settings(feature)
      return {} if settings.empty?

      errors = model_changed ? retest_errors(unchanged(settings)) : {}
      return errors if errors.any?

      call = ::Settings::UpdateService.new(user: current_user).call(settings)
      call.success? ? {} : errors_by_setting(call.errors, settings)
    end

    def unchanged(settings)
      settings.select { |name, value| value.present? && value == Setting.public_send(name).to_s }
    end

    def retest_errors(settings)
      check = AI::TextTransforms::SettingsCheck.new

      settings.each_with_object({}) do |(name, value), errors|
        key, options = check.public_send(CHECKS.fetch(name), value)
        errors[field_for(key, name)] = check.message(key, options) if key
      end
    end

    def submitted_settings(feature)
      return {} unless text_assistant?(feature)

      binding_params.slice(*SETTINGS).to_h.symbolize_keys.transform_values { |value| value.to_s.strip }
    end

    # The settings contract reports its errors on base, with a key that starts with the name of the setting.
    def errors_by_setting(errors, settings)
      errors.each_with_object({}) do |error, by_setting|
        field = field_for(error.type, settings.keys.first)
        by_setting[field] = [by_setting[field], error.message].compact.join(" ")
      end
    end

    def field_for(key, fallback)
      return :model_id if key.to_s.start_with?("ai_text_assistant_model")

      SETTINGS.find { |name| key.to_s.start_with?(name.to_s) } || fallback
    end

    def render_errors(feature, binding, settings_errors = {})
      message = (binding.errors.full_messages + settings_errors.values).join(" ")
      return redirect_with_error(feature, message) unless text_assistant?(feature)

      update_via_turbo_stream(component: details_component(feature, binding, settings_errors))
      respond_with_turbo_streams(status: :unprocessable_content) do |format|
        format.html { redirect_with_error(feature, message) }
      end
    end

    def redirect_with_error(feature, message)
      flash[:error] = message
      redirect_to return_path(feature), status: :see_other
    end

    def details_component(feature, binding, settings_errors)
      LlmConnections::TextAssistantDetailsComponent.new(feature:, connection: @connection, binding:, settings_errors:,
                                                        submitted_settings: submitted_settings(feature))
    end

    # The probe may just have proven the chosen model cannot do what the feature
    # requires; confirming that save would report a working configuration that
    # Llm::Runtime immediately resolves as incapable.
    def confirm_assignment(feature, verdict)
      if verdict&.blocking?
        flash[:error] = t("admin.llm_feature_bindings.update.model_incapable",
                          feature: feature.label,
                          capability: Llm::Capabilities.label(verdict.capability))
      else
        flash[:notice] = t("admin.llm_feature_bindings.update.success", feature: feature.label)
      end
    end

    def binding_params
      @binding_params ||= params.expect(llm_feature_binding: [:model_id, *SETTINGS])
    end

    # The verdict that actually matters is the one for the model an administrator
    # just chose, so it is fetched now rather than left unknown until first use.
    def probe_capabilities(feature, binding)
      return if feature.requires.empty? || binding.model_id.blank?

      LlmConnections::DetectCapabilitiesService.new(@connection).detect(binding.model_id).result
    end
  end
end
