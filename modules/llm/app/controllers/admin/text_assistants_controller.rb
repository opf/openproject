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
  class TextAssistantsController < ApplicationController
    include OpTurbo::ComponentStream

    layout "admin"
    menu_item :text_actions

    SETTINGS = %i[ai_text_assistant_thinking ai_text_assistant_temperature].freeze
    RETESTS = {
      ai_text_assistant_thinking: :thinking_retest_error,
      ai_text_assistant_temperature: :temperature_retest_error
    }.freeze

    before_action :require_feature
    before_action :require_admin
    before_action :set_connection
    before_action :require_available

    def update
      binding = feature_binding
      model_changed = assign_model(binding)
      return render_errors(binding) unless save_binding(binding)

      errors = settings_errors(model_changed:)
      return render_errors(binding, errors) if errors.any?

      flash[:notice] = t("admin.llm_feature_bindings.update.success_text_assistant")
      redirect_to admin_text_actions_path, status: :see_other
    end

    def refresh_form
      binding = feature_binding
      assign_model(binding)

      update_via_turbo_stream(component: details_component(binding))
      respond_with_turbo_streams
    end

    private

    def feature = OpenProject::Llm::Features[:description_assistant]

    def set_connection
      @connection = LlmConnection.current
    end

    def require_available
      return if LlmConnection.available?

      flash[:notice] = t("admin.llm_connections.disabled_notice")
      redirect_to llm_connection_path, status: :see_other
    end

    def require_feature
      render_404 unless OpenProject::FeatureDecisions.llm_connection_active?
    end

    def feature_binding
      @connection.feature_bindings.find_or_initialize_by(feature_key: feature.key.to_s)
    end

    def assign_model(binding)
      previous_model = binding.resolved_model
      binding.llm_model_id = binding_params[:llm_model_id].presence
      binding.resolved_model != previous_model
    end

    def save_binding(binding)
      return binding.save unless binding.resolved_model.nil?

      binding.errors.add(:llm_model_id, :blank)
      false
    end

    def settings_errors(model_changed:)
      settings = submitted_settings
      errors = model_changed && retest? ? retest_errors(settings) : {}
      return errors if errors.any? || settings.empty?

      call = ::Settings::UpdateService.new(user: current_user).call(settings)
      call.success? ? {} : errors_by_setting(call.errors, settings)
    end

    def retest?
      OpenProject::FeatureDecisions.ai_text_actions_active? && EnterpriseToken.allows_to?(:text_assistant)
    end

    def retest_errors(settings)
      check = AI::TextTransforms::SettingsCheck.new

      kept_values(settings).each_with_object({}) do |(name, value), errors|
        key, options = check.public_send(RETESTS.fetch(name), value)
        errors[field_for(key, name)] = check.message(key, options) if key
      end
    end

    def kept_values(settings)
      SETTINGS.index_with { |name| Setting.public_send(name).to_s }
              .select { |name, value| value.present? && settings.fetch(name, value) == value }
    end

    def submitted_settings
      binding_params.slice(*SETTINGS).to_h.symbolize_keys.transform_values { |value| value.to_s.strip }
    end

    def errors_by_setting(errors, settings)
      errors.each_with_object({}) do |error, by_setting|
        field = field_for(error.type, settings.keys.first)
        by_setting[field] = [by_setting[field], error.message].compact.join(" ")
      end
    end

    def field_for(key, fallback)
      return :llm_model_id if key.to_s.start_with?("ai_text_assistant_model")

      SETTINGS.find { |name| key.to_s.start_with?(name.to_s) } || fallback
    end

    def render_errors(binding, settings_errors = {})
      update_via_turbo_stream(component: details_component(binding, settings_errors))
      respond_with_turbo_streams(status: :unprocessable_content) do |format|
        format.html do
          flash[:error] = (binding.errors.full_messages + settings_errors.values).join(" ")
          redirect_to admin_text_actions_path, status: :see_other
        end
      end
    end

    def details_component(binding, settings_errors = {})
      LlmConnections::TextAssistantDetailsComponent.new(feature:, connection: @connection, binding:,
                                                        picked_provider_id: params.dig(:llm_feature_binding, :provider_id),
                                                        settings_errors:, submitted_settings:)
    end

    def binding_params
      @binding_params ||= params.expect(llm_feature_binding: [:llm_model_id, *SETTINGS])
    end
  end
end
