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
  # Turns the text assistant's thinking setting into the thinking request RubyLLM sends.
  #
  # The controls a model has (effort values, a toggle or a token budget) come from RubyLLM's
  # model registry, and a blank setting turns thinking off where the model allows it. For a model
  # the registry does not know, the administrator names the value the server expects, and a
  # blank value sends nothing.
  class ThinkingControl
    ON = "on"
    NONE = "none"

    Options = Data.define(:kind, :choices)

    def initialize(connection:, model_id:)
      @connection = connection
      @model_id = model_id
    end

    def options
      return Options.new(kind: :unsupported, choices: []) if blocked?
      return Options.new(kind: :free_text, choices: []) if info.nil?
      return Options.new(kind: :unsupported, choices: []) if info.reasoning_options.empty?

      Options.new(kind: :select, choices: choices)
    end

    def free_text? = options.kind == :free_text

    def accepts?(value)
      value = value.to_s.strip

      value.blank? || value == NONE || options.choices.include?(value)
    end

    def enabled?(value)
      value = value.to_s.strip

      case options.kind
      when :unsupported then false
      when :free_text then value.present? && value != NONE
      else options.choices.include?(value) && value.present?
      end
    end

    def apply(chat, value)
      value = value.to_s.strip

      case options.kind
      when :unsupported then chat
      when :free_text then value.blank? ? chat : chat.with_thinking(effort: value)
      else apply_known(chat, value)
      end
    end

    private

    attr_reader :connection, :model_id

    # A value the model does not offer counts as off, as the select shows it.
    def apply_known(chat, value)
      if value == ON && options.choices.include?(ON)
        chat.with_thinking(true)
      elsif options.choices.include?(value) && value.present?
        chat.with_thinking(effort: value)
      else
        off_possible? ? chat.with_thinking(false) : chat
      end
    end

    def blocked?
      connection.capability_verdicts.for_model(model_id).blocking([:reasoning]).exists?
    end

    def info
      return @info if defined?(@info)

      @info = RubyLLM.models.find(model_id, provider: connection.api_format.to_sym)
    rescue StandardError
      @info = nil
    end

    def choices
      efforts = info.reasoning_option_values(:effort).without("none")

      [""] + (efforts.presence || [ON])
    end

    def off_possible?
      RubyLLM::Thinking::Controls.new(info).disable.present?
    rescue StandardError
      false
    end
  end
end
