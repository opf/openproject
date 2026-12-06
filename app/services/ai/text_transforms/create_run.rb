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
    class CreateRun
      def initialize(user:, context:, content:, action: nil, instruction: nil, availability: Availability.new(user:))
        raise ArgumentError, "Pass either an action or an instruction" if action && instruction.present?

        @user = user
        @action = action
        @instruction = instruction.presence
        @context = context
        @content = content
        @availability = availability
      end

      def call
        run = build_run
        return unavailable(run) unless availability_result&.available?
        return ServiceResult.failure(result: run, errors: run.errors) unless run.save

        AI::TextTransformJob.perform_later(run.id)
        ServiceResult.success(result: run)
      end

      private

      attr_reader :user, :action, :instruction, :context, :content, :availability

      def availability_result
        return @availability_result if defined?(@availability_result)

        @availability_result =
          if instruction
            availability.instructions
          elsif action
            availability.action(action, context)
          end
      end

      def unavailable(run)
        error = instruction ? :instruction_not_available : :not_available
        run.errors.add(:base, error, reason: availability_result&.reason || :unknown_action)
        ServiceResult.failure(result: run, errors: run.errors)
      end

      def build_run
        AI::TextTransformRun.new(user:, action:, instruction:, input: content, system_prompt:)
      end

      def system_prompt
        return "" if action.nil? && instruction.nil?

        Prompt.build(action:, instruction:, context:, content:).system
      end
    end
  end
end
