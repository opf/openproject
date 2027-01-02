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
  class TextTransformGateway < AI::TextTransforms::Gateway
    FEATURE = :description_assistant
    MONOTONIC_CLOCK = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }

    def initialize(clock: MONOTONIC_CLOCK)
      super()
      @clock = clock
    end

    def readiness
      ready = resolution.ready?
      Readiness.new(ready, ready ? nil : resolution.status)
    end

    def thinking_options
      control = thinking_control
      return super if control.nil?

      options = control.options
      ThinkingOptions.new(kind: options.kind, choices: options.choices)
    end

    def check_thinking(value)
      control = thinking_control
      return super if control.nil?
      return ThinkingCheck.new(state: :accepted, reason: nil) if value.blank?
      return probe_thinking(value) if control.free_text?

      ThinkingCheck.new(state: control.accepts?(value) ? :accepted : :rejected, reason: nil)
    end

    def temperature_options
      control = temperature_control
      return super if control.nil?

      options = control.options
      muted_by_thinking = control.muted_by_thinking?(thinking_control.enabled?(Setting.ai_text_assistant_thinking))
      TemperatureOptions.new(kind: options.kind, min: options.min, max: options.max, muted_by_thinking:)
    end

    def check_temperature(value, thinking: Setting.ai_text_assistant_thinking)
      control = temperature_control
      return super if control.nil?
      return ThinkingCheck.new(state: :accepted, reason: nil) unless control.free_text?

      result = temperature_probe(thinking).call(resolution.model_id, value)
      ThinkingCheck.new(state: result.state, reason: result.reason)
    end

    def stream(system:, user:, timeout:, temperature: nil, deadline: nil, &)
      text = complete(system:, user:, timeout:, temperature:, deadline:, &).content.to_s
      raise AI::TextTransforms::Errors::Upstream, "empty completion" if text.strip.empty?

      text
    rescue Llm::Errors::Error => e
      raise translate(e)
    end

    PROBES = { thinking: Llm::Probes::ThinkingProbe, temperature: Llm::Probes::TemperatureProbe }.freeze
    private_constant :PROBES

    private

    class ParameterRejected < StandardError
      attr_reader :parameter

      def initialize(parameter)
        super(parameter.to_s)
        @parameter = parameter
      end
    end
    private_constant :ParameterRejected

    def resolution
      @resolution ||= Llm::Runtime.for(FEATURE)
    end

    def complete(system:, user:, timeout:, temperature:, deadline:, &)
      thinking = true

      begin
        retryable = [(:temperature unless temperature.nil?), (:thinking if thinking)].compact
        ask(request(system:, timeout: attempt_timeout(timeout, deadline), temperature:, thinking:), user, retryable:, &)
      rescue ParameterRejected => e
        e.parameter == :thinking ? thinking = false : temperature = nil
        retry
      end
    end

    def attempt_timeout(timeout, deadline)
      return timeout if deadline.nil?

      remaining = deadline - @clock.call
      raise AI::TextTransforms::Errors::TimedOut, "deadline exceeded" unless remaining.positive?

      [timeout, remaining].min
    end

    def request(system:, timeout:, temperature:, thinking:)
      chat = chat(system:, timeout:)
      return temperature_control.apply(chat, temperature) unless thinking

      value = Setting.ai_text_assistant_thinking
      temperature_control.apply(thinking_control.apply(chat, value), temperature,
                                thinking: thinking_control.enabled?(value))
    end

    def temperature_probe(thinking)
      Llm::Probes::TemperatureProbe.new(resolution.model.inference_provider,
                                        thinking: ->(chat) { thinking_control.apply(chat, thinking) })
    end

    def probe_thinking(value)
      result = Llm::Probes::ThinkingProbe.new(resolution.model.inference_provider).call(resolution.model_id, value)
      ThinkingCheck.new(state: result.state, reason: result.reason)
    end

    def thinking_control
      return unless resolution.ready?

      Llm::ThinkingControl.new(connection: resolution.model.inference_provider, model_id: resolution.model_id)
    end

    def chat(system:, timeout:)
      resolution.chat(timeout:, max_retries: 0).with_instructions(system)
    end

    def temperature_control
      return unless resolution.ready?

      Llm::TemperatureControl.new(connection: resolution.model.inference_provider, model_id: resolution.model_id)
    end

    def ask(chat, user, retryable:)
      streamed = false
      consumer_error = nil
      chat.ask(user) do |chunk|
        streamed ||= chunk.content.present?
        yield chunk.content.to_s
      rescue StandardError => e
        consumer_error = e
        raise
      end
    rescue Llm::Errors::Error => e
      raise consumer_error if consumer_error

      rejected = rejected_parameter(e, retryable) unless streamed
      raise ParameterRejected, rejected if rejected

      raise
    end

    def rejected_parameter(error, retryable)
      retryable.find { |parameter| PROBES.fetch(parameter).refused?(error) }
    end

    def translate(error)
      case error
      when Llm::Errors::NotReady, Llm::Errors::ConfigurationError
        AI::TextTransforms::Errors::NotAvailable.new(error.message)
      when Llm::Errors::RateLimitedError
        AI::TextTransforms::Errors::RateLimited.new(error.message)
      when Llm::Errors::ContextLengthError
        AI::TextTransforms::Errors::ContextTooLong.new(error.message)
      when Llm::Errors::TimeoutError
        AI::TextTransforms::Errors::TimedOut.new(error.message)
      when Llm::Errors::ConnectionError
        AI::TextTransforms::Errors::ConnectionFailed.new(error.message)
      else
        AI::TextTransforms::Errors::Upstream.new(error.message)
      end
    end
  end
end
