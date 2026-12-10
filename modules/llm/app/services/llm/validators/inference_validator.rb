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
  module Validators
    # Whether the server will actually answer a request.
    #
    # This is the only check that proves a connection works, and the only one
    # available at all for a deployment that publishes no model list. It is also
    # the only one that costs money, so it runs on demand rather than on the
    # schedule -- see InferenceProvider#deep_health_check.
    class InferenceValidator < HealthReports::ValidatorGroup
      PROMPT = "ping"

      def self.key = :inference

      private

      def validate
        chat_model = chat_model_id
        embedding_model = subject.embedding_model_ids.first

        if chat_model.blank? && embedding_model.present?
          register_checks(:embedding_round_trip)
          return embedding_round_trip(embedding_model)
        end

        register_checks(:chat_round_trip)
        return warn_check(:chat_round_trip, :no_model_to_test) if chat_model.blank?

        round_trip(chat_model)
      end

      # Same request the capability probe sends, so it is read the same way.
      def embedding_round_trip(model_id)
        result = Llm::Probes::EmbeddingsProbe.new(subject).call(model_id, skip_custom_dimensions: true).fetch(:embeddings)
        return pass_check(:embedding_round_trip) if result.state == :supported

        embedding_failure(model_id, result)
      end

      def embedding_failure(model, result)
        case result.detail.fetch("reason") { "http_#{result.detail['http_status']}" }
        when "unauthorized" then fail_check(:embedding_round_trip, :invalid_api_key)
        when "timeout_error" then fail_check(:embedding_round_trip, :request_timed_out)
        when "http_404" then fail_check(:embedding_round_trip, :model_not_served, context: { model: })
        when "unexpected_body" then warn_check(:embedding_round_trip, :empty_completion, context: { model: })
        when /\Ahttp_(\d+)\z/
          fail_check(:embedding_round_trip, :embedding_failed, context: { model:, status: Regexp.last_match(1) })
        else fail_check(:embedding_round_trip, :connection_error)
        end
      end

      def round_trip(model_id)
        answer = session.chat(model_id).with_temperature(0).ask(PROMPT)

        if answer.content.to_s.strip.empty?
          warn_check(:chat_round_trip, :empty_completion, context: { model: model_id })
        else
          pass_check(:chat_round_trip)
        end
      rescue Llm::Errors::AuthenticationError
        fail_check(:chat_round_trip, :invalid_api_key)
      rescue Llm::Errors::TimeoutError
        fail_check(:chat_round_trip, :request_timed_out)
      rescue Llm::Errors::ApiError => e
        answered_with_error(e, model_id)
      rescue Llm::Errors::Error
        fail_check(:chat_round_trip, :connection_error)
      end

      def answered_with_error(error, model_id)
        if error.status == 404
          fail_check(:chat_round_trip, :model_not_served, context: { model: model_id })
        else
          fail_check(:chat_round_trip, :chat_failed, context: { model: model_id, status: error.status.to_s })
        end
      end

      # The configured default first if it is on this provider, so the check
      # exercises what features will actually use rather than an arbitrary entry
      # in the catalogue. Without one, a model that can chat and is switched on,
      # never one that only embeds.
      def chat_model_id
        default = LlmConnection.current.default_chat_model
        return default.external_id if default&.inference_provider_id == subject.id

        subject.chat_model_ids.first
      end

      # Never retried: a failing check should report the failure, not pay for it
      # three more times.
      def session
        Llm::Session.for(subject, timeout: Llm::Session::PROBE_TIMEOUT, max_retries: 0)
      end
    end
  end
end
