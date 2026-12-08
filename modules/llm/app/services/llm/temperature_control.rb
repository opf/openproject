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
  # Whether a model takes a custom temperature, and within which bounds.
  #
  # For a model the RubyLLM registry knows, the bounds are the range of the provider, as the registry
  # lists none per model. For a model it does not know, any number from zero is offered, and a value
  # is tested with a short request when it is saved.
  class TemperatureControl
    RANGES = { "anthropic" => 0.0..1.0, "mistral" => 0.0..1.5 }.freeze
    DEFAULT_RANGE = 0.0..2.0
    REFUSE_WHILE_THINKING = %w[anthropic openai azure].freeze

    Options = Data.define(:kind, :min, :max)

    def initialize(connection:, model_id:)
      @connection = connection
      @model_id = model_id
    end

    def options
      return Options.new(kind: :free_text, min: 0.0, max: nil) if info.nil?
      return Options.new(kind: :unsupported, min: nil, max: nil) if unsupported?

      range = RANGES.fetch(format, DEFAULT_RANGE)
      Options.new(kind: :range, min: range.begin, max: range.end)
    end

    def free_text? = options.kind == :free_text

    def muted_by_thinking?(thinking)
      thinking && options.kind == :range && REFUSE_WHILE_THINKING.include?(format)
    end

    def apply(chat, temperature, thinking: false)
      return chat if temperature.nil? || options.kind == :unsupported || muted_by_thinking?(thinking)

      chat.with_temperature(bounded(temperature))
    end

    private

    attr_reader :connection, :model_id

    # Claude models keep the bounds and rules of Anthropic on other providers, such as Azure, where
    # the registry gives their entries no family.
    def format
      [model_id, info&.id, info&.family].any? { it.to_s.include?("claude") } ? "anthropic" : connection.api_format.to_s
    end

    def bounded(temperature)
      bounds = options
      temperature = [temperature, bounds.min].max
      bounds.max ? [temperature, bounds.max].min : temperature
    end

    def unsupported?
      metadata = info.metadata.to_h

      [metadata[:temperature], metadata["temperature"]].include?(false)
    end

    def info
      return @info if defined?(@info)

      @info = RubyLLM.models.find(model_id, provider: connection.api_format.to_sym)
    rescue RubyLLM::ModelNotFoundError
      @info = nil
    end
  end
end
