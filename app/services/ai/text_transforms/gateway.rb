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
    class Gateway
      Readiness = Data.define(:ready, :reason) do
        def ready? = ready
      end

      # How the thinking setting is offered: a :select of +choices+ when the model's thinking
      # controls are known, a :free_text field when they are not, :unsupported when the model
      # cannot think, and :unavailable while no model can be resolved.
      ThinkingOptions = Data.define(:kind, :choices)

      # What a test request found out about a thinking value: :accepted, :rejected or :inconclusive.
      ThinkingCheck = Data.define(:state, :reason) do
        def accepted? = state == :accepted
        def rejected? = state == :rejected

        # Why a test request gave no clear answer, as the end of a sentence.
        def reason_message
          scope = "admin.text_actions.unchecked_reasons"
          I18n.t(reason.to_s, scope:, default: I18n.t(:default, scope:))
        end
      end

      # The bounds of the temperature a model takes: :range for a model the registry knows,
      # :free_text with only a lower bound for one it does not know, :unsupported for a model that
      # takes no custom temperature, or :unavailable while no model can be resolved.
      TemperatureOptions = Data.define(:kind, :min, :max)

      def thinking_options = ThinkingOptions.new(kind: :unavailable, choices: [])

      def temperature_options = TemperatureOptions.new(kind: :unavailable, min: nil, max: nil)

      def check_temperature(_value) = ThinkingCheck.new(state: :inconclusive, reason: :not_configured)

      def check_thinking(_value) = ThinkingCheck.new(state: :inconclusive, reason: :not_configured)

      class << self
        attr_accessor :factory

        def build = Gateway.factory&.call || NullGateway.new
      end
    end
  end
end
