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
  module TextActions
    class SaveInstructionService
      NAMING_PROMPT = <<~TEXT.squish
        Give the writing instruction that follows a short name, so that it can be listed in a menu of actions.
        Answer with the name only: at most four words, in the language of the instruction,
        without quotes and without a full stop.
      TEXT
      NAMING_TIMEOUT = 5
      MAX_NAME_LENGTH = 60
      FALLBACK_NAME_LENGTH = 40

      def initialize(user:, run:, gateway: AI::TextTransforms::Gateway.build)
        @user = user
        @run = run
        @gateway = gateway
      end

      def call
        return already_saved if run.saved_action

        label = suggested_label
        run.with_lock { run.saved_action ? already_saved : save_as(label) }
      end

      private

      attr_reader :user, :run, :gateway

      def already_saved
        ServiceResult.success(result: run.saved_action)
      end

      def save_as(label)
        result = AI::TextActions::CreateService
                   .new(user:, model: AI::TextAction.new(user:))
                   .call(label:, prompt: run.instruction)
        run.update_columns(saved_action_id: result.result.id) if result.success?
        result
      end

      # Naming is a convenience, so no answer of the LLM keeps the instruction from being saved.
      def suggested_label
        answer = gateway.answer(system: NAMING_PROMPT, user: run.instruction, timeout: NAMING_TIMEOUT)
        cleaned_name(answer).presence || fallback_label
      rescue StandardError => e
        Rails.logger.warn { "Naming a saved text assistant instruction failed: #{e.class}: #{e.message}" }
        fallback_label
      end

      def cleaned_name(answer)
        answer.to_s.squish.delete("\"“”„«»").sub(/[.:;!]+\z/, "").truncate(MAX_NAME_LENGTH, separator: " ", omission: "")
      end

      def fallback_label
        run.instruction.squish.truncate(FALLBACK_NAME_LENGTH, separator: " ", omission: "…")
      end
    end
  end
end
