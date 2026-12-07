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
    class ResultPaneState
      STATES = %w[composing generating done failed stopped cancelled].freeze

      Composition = Data.define(:instruction, :input, :source_run)

      attr_reader :run, :scope, :request_id, :context, :rejection, :composition

      delegate :work_package, :project, to: :context
      delegate :ids, to: :context, prefix: true
      delegate :mentions_converted?, to: :applicable

      def self.rejected(message:, label:, scope:, request_id:, context: Context.none, instruction: nil)
        new(run: nil, scope:, request_id:, label:, context:, rejection: message, instruction:)
      end

      def self.composing(scope:, request_id:, context: Context.none, instruction: "", input: nil, source_run: nil)
        new(run: nil, scope:, request_id:, context:, composition: Composition.new(instruction:, input:, source_run:))
      end

      def initialize(run:, scope:, request_id:, context: Context.none, label: nil, rejection: nil,
                     instruction: nil, composition: nil)
        @run = run
        @scope = scope
        @request_id = request_id
        @context = context
        @label = label
        @rejection = rejection
        @instruction = instruction
        @composition = composition
      end

      def label
        return I18n.t("ai.text_transform.pane.instruction_title") if instruction_pane?

        (@label || run&.action&.label).to_s
      end

      def state
        @state ||= if composition
                     "composing"
                   elsif run
                     run_state
                   else
                     "failed"
                   end
      end

      def instruction_pane?
        composition.present? || !@instruction.nil? || run&.instruction?
      end

      def instruction
        (composition&.instruction || @instruction || run&.instruction).to_s
      end

      def compose_input
        composition&.input
      end

      def rerun_of
        composition ? composition.source_run&.uuid : run&.uuid
      end

      def editable?
        !!run&.instruction? && state == "done"
      end

      def saved_action
        run&.saved_action
      end

      def savable?
        editable? && saved_action.nil? && Availability.user_defined_allowed?
      end

      def retryable?
        run.present? && run.failed?
      end

      def text
        @text ||= completed_event ? completed_event.payload["text"].to_s : streamed_text
      end

      def applicable_text
        applicable.call
      end

      def error_message
        rejection.presence ||
          error_event&.payload&.dig("message").presence ||
          run&.error_message.presence ||
          I18n.t("ai.text_transform.errors.upstream_error")
      end

      def last_seq
        events.last&.seq.to_i
      end

      def uuid
        run&.uuid || composition&.source_run&.uuid || "rejected"
      end

      private

      def events
        @events ||= run ? run.events.sort_by(&:seq) : []
      end

      def applicable
        @applicable ||= ApplicableText.new(text, input: run&.input)
      end

      def run_state
        case run.status
        when "succeeded" then "done"
        when "failed" then blocked? ? "stopped" : "failed"
        when "cancelled" then "cancelled"
        else "generating"
        end
      end

      def completed_event
        events.rfind { |event| event.kind == "completed" }
      end

      def streamed_text
        events.select { |event| event.kind == "text_delta" }.map { |event| event.payload["delta"] }.join
      end

      def error_event
        return @error_event if defined?(@error_event)

        @error_event = events.rfind { |event| event.kind == "error" }
      end

      def blocked?
        error_event&.payload&.dig("reason") == "blocked"
      end
    end
  end
end
