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
  module Probes
    # Determines whether a server accepts a thinking value for a model, by sending a request with it.
    #
    # An accepted request shows that the server takes the value, not that the model changes its
    # behavior: vLLM, llama.cpp and Ollama drop parameters they do not understand. Only a 400 that
    # names the thinking setting counts as a refusal, anything else says nothing about the value.
    class ThinkingProbe
      PROBE_INPUT = "Reply with OK."
      MAX_OUTPUT_TOKENS = 16
      REFUSAL = /reasoning|thinking|effort/i

      Result = Data.define(:state, :reason) do
        def accepted? = state == :accepted
        def rejected? = state == :rejected
      end

      # Whether a request failed because the server or RubyLLM refused the thinking setting.
      def self.refused?(error)
        return true if error.cause.is_a?(ArgumentError)

        error.instance_of?(Llm::Errors::InvalidInputError) && error.status == 400 && error.cause&.message.to_s.match?(REFUSAL)
      end

      def initialize(connection)
        @connection = connection
      end

      def call(model_id, value)
        session.chat(model_id).with_thinking(effort: value).with_max_output_tokens(MAX_OUTPUT_TOKENS).ask(PROBE_INPUT)
        Result.new(state: :accepted, reason: nil)
      rescue Llm::Errors::Error => e
        self.class.refused?(e) ? Result.new(state: :rejected, reason: :refused) : inconclusive(reason_for(e))
      end

      private

      attr_reader :connection

      def session
        @session ||= Llm::Session.for(connection, timeout: Llm::Session::PROBE_TIMEOUT, max_retries: 0)
      end

      def reason_for(error)
        case error
        when Llm::Errors::AuthenticationError then "unauthorized"
        when Llm::Errors::ApiError then "http_#{error.status}"
        else error.class.name.demodulize.underscore
        end
      end

      def inconclusive(reason)
        Result.new(state: :inconclusive, reason:)
      end
    end
  end
end
