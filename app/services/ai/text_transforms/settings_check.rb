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

module AI
  module TextTransforms
    class SettingsCheck
      ERROR_SCOPE = "activerecord.errors.models.setting.attributes.base"

      def initialize(gateway: Gateway.build)
        @gateway = gateway
      end

      def thinking_error(value)
        error_for(gateway.check_thinking(value), :ai_text_assistant_thinking)
      end

      def thinking_retest_error(value)
        thinking_error(value) if gateway.thinking_options.kind == :free_text
      end

      def temperature_error(value, thinking: nil)
        return if value.blank?

        temperature = Float(value, exception: false)
        return [:ai_text_assistant_temperature_not_a_number, {}] unless temperature&.finite?
        return [:ai_text_assistant_temperature_negative, {}] if temperature.negative?

        setting_error(temperature_problem(temperature, thinking:), :ai_text_assistant_temperature)
      end

      def temperature_problem(temperature, thinking: nil)
        bounds = gateway.temperature_options

        case bounds.kind
        when :unsupported then [:not_allowed, {}]
        when :range then range_problem(temperature, bounds)
        when :free_text then check_problem(gateway.check_temperature(temperature, **{ thinking: }.compact))
        end
      end

      def temperature_retest_error(value)
        temperature_error(value) if gateway.temperature_options.kind == :free_text
      end

      def message(key, options) = I18n.t(key, scope: ERROR_SCOPE, **options)

      private

      attr_reader :gateway

      def range_problem(temperature, bounds)
        [:out_of_range, { min: bounds.min, max: bounds.max }] unless (bounds.min..bounds.max).cover?(temperature)
      end

      def check_problem(check)
        return if check.accepted?
        return [:rejected, {}] if check.rejected?
        return [:model_not_offered, {}] if check.reason.to_s == "http_404"

        [:unchecked, { reason: check.reason_message }]
      end

      def error_for(check, setting) = setting_error(check_problem(check), setting)

      def setting_error(problem, setting)
        key, options = problem
        return if key.nil?
        return [:ai_text_assistant_model_not_offered, {}] if key == :model_not_offered

        [:"#{setting}_#{key}", options]
      end
    end
  end
end
