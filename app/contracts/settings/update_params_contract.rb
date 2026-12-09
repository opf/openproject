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

module Settings
  class UpdateParamsContract < ::ParamsContract
    include RequiresAdminGuard

    validate :journal_aggregation_time_minutes_is_within_bounds
    validate :restricted_password_login_requires_sso_provider
    validate :ai_text_assistant_thinking_is_accepted
    validate :ai_text_assistant_temperature_is_valid

    protected

    def ai_text_assistant_temperature_is_valid
      value = params[:ai_text_assistant_temperature]&.strip
      return if value.nil? || value == Setting.ai_text_assistant_temperature.to_s

      error, options = ai_text_assistant_temperature_error(value)
      errors.add(:base, error, **options) if error
    end

    def ai_text_assistant_temperature_error(value)
      return [:ai_text_assistant_unavailable, {}] unless text_assistant_available?

      AI::TextTransforms::SettingsCheck.new.temperature_error(value, thinking: params[:ai_text_assistant_thinking]&.strip)
    end

    def text_assistant_available?
      OpenProject::FeatureDecisions.ai_text_actions_active? && EnterpriseToken.allows_to?(:text_assistant)
    end

    def ai_text_assistant_thinking_is_accepted
      value = params[:ai_text_assistant_thinking]&.strip
      return if value.nil? || value == Setting.ai_text_assistant_thinking.to_s

      error, options = ai_text_assistant_thinking_error(value)
      errors.add(:base, error, **options) if error
    end

    def ai_text_assistant_thinking_error(value)
      return [:ai_text_assistant_unavailable, {}] unless text_assistant_available?

      AI::TextTransforms::SettingsCheck.new.thinking_error(value)
    end

    def journal_aggregation_time_minutes_is_within_bounds
      value = params[:journal_aggregation_time_minutes]
      return if value.nil?

      allowed = Settings::Definition[:journal_aggregation_time_minutes].allowed
      unless allowed.cover?(value.to_i)
        errors.add :base, :journal_aggregation_time_minutes_is_out_of_bounds, min: allowed.min, max: allowed.max
      end
    end

    def restricted_password_login_requires_sso_provider
      return unless params[:password_login].in?([Users::PasswordLogin::EXCEPT_SSO, Users::PasswordLogin::NONE])
      return if Users::PasswordLogin.omniauth_configured?

      errors.add :base, :password_login_requires_sso_provider
    end
  end
end
