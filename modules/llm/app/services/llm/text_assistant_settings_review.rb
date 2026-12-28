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

module Llm
  # Which stored settings of the text assistant do not fit a model, judged from what is known about
  # the model, without sending a request.
  class TextAssistantSettingsReview
    def initialize(connection:, model_id:)
      @thinking = ThinkingControl.new(connection:, model_id:)
      @temperature = TemperatureControl.new(connection:, model_id:)
    end

    # The names of the settings a request adjusts or leaves out.
    def unfit
      @unfit ||= [unfit_thinking, unfit_default_temperature, *unfit_action_temperatures].compact
    end

    # The names of the temperatures a request leaves out, as the provider refuses one while the model thinks.
    def muted_by_thinking
      return [] unless temperature.muted_by_thinking?(thinking.enabled?(thinking_value))

      [default_temperature_name, *actions.map { action_name(it) }].compact
    end

    # Whether a value is sent that only a request could judge. An unknown model gets any thinking
    # value as it is, "none" included.
    def unverified?
      (thinking_value.present? && thinking.free_text?) ||
        ([default_temperature, *actions].compact.any? && temperature.free_text?)
    end

    private

    attr_reader :thinking, :temperature

    def thinking_value = Setting.ai_text_assistant_thinking.to_s.strip

    # A model that cannot think ignores the value and its field is disabled, so it is no finding.
    def unfit_thinking
      return if thinking.options.kind != :select || thinking.accepts?(thinking_value)

      I18n.t(:setting_ai_text_assistant_thinking)
    end

    def default_temperature = Float(Setting.ai_text_assistant_temperature.presence, exception: false)

    def default_temperature_name
      I18n.t(:setting_ai_text_assistant_temperature) unless default_temperature.nil?
    end

    def unfit_default_temperature
      default_temperature_name unless default_temperature.nil? || fits?(default_temperature)
    end

    def actions
      @actions ||= AI::TextAction.active.where.not(temperature: nil).ordered.to_a
    end

    def unfit_action_temperatures
      actions.reject { fits?(it.temperature) }.map { action_name(it) }
    end

    def action_name(action) = I18n.t("llm.text_assistant_settings.action_temperature", action: action.label)

    def fits?(value)
      options = temperature.options

      options.kind != :range || value.between?(options.min, options.max)
    end
  end
end
