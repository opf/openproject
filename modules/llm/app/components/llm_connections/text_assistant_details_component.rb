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
  # The model, thinking effort and default temperature of the text assistant as a section of the Text
  # assistant page.
  class TextAssistantDetailsComponent < FeatureBindingFormComponent
    def self.wrapper_key(_object = nil) = "llm-text-assistant-details"

    def initialize(feature:, connection:, binding: nil, picked_provider_id: nil, settings_errors: {}, submitted_settings: {})
      super(feature:, connection:, binding:, picked_provider_id:)
      @settings_errors = settings_errors
      @submitted_settings = submitted_settings
    end

    # A model that failed to save is reported on the field, not as one the server stopped offering.
    def dangling? = binding.present? && !binding.changed? && binding.dangling?

    def thinking_options
      gateway&.thinking_options
    end

    def temperature_options
      gateway&.temperature_options
    end

    private

    attr_reader :settings_errors, :submitted_settings

    def gateway
      return unless settings_available?

      @gateway ||= AI::TextTransforms::Gateway.build
    end

    def settings_available?
      OpenProject::FeatureDecisions.ai_text_actions_active? && EnterpriseToken.allows_to?(:text_assistant)
    end
  end
end
