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
    class Availability
      REASONS = %i[
        feature_disabled
        llm_unavailable
        action_inactive
        user_defined_disabled
        not_owner
        area_mismatch
        context_required
        type_mismatch
        template_missing
      ].freeze

      Result = Data.define(:available, :reason) do
        def available? = available
      end

      def initialize(user:, gateway: Gateway.build)
        @user = user
        @gateway = gateway
      end

      def self.user_defined_allowed?
        Setting.ai_text_actions_user_defined?
      end

      def assistant
        @assistant ||= check_assistant
      end

      def action(action, context)
        return assistant unless assistant.available?

        action_matches(action, context)
      end

      def instructions
        return assistant unless assistant.available?
        return Result.new(false, :user_defined_disabled) unless self.class.user_defined_allowed?

        Result.new(true, nil)
      end

      def runnable(action)
        return assistant unless assistant.available?

        reason = ownership_reason(action) || (:action_inactive unless action.active?)
        Result.new(reason.nil?, reason)
      end

      def actions_for(context)
        return [] unless assistant.available?

        candidates
          .active
          .personal_first
          .includes(:types)
          .select { |candidate| action_matches(candidate, context).available? }
      end

      private

      attr_reader :user, :gateway

      def candidates
        self.class.user_defined_allowed? ? AI::TextAction.visible_to(user) : AI::TextAction.instance
      end

      def check_assistant
        if !OpenProject::FeatureDecisions.ai_text_actions_active?
          Result.new(false, :feature_disabled)
        elsif !gateway.readiness.ready?
          Result.new(false, :llm_unavailable)
        else
          Result.new(true, nil)
        end
      end

      def action_matches(action, context)
        reason = mismatch_reason(action, context)
        reason ? Result.new(false, reason) : Result.new(true, nil)
      end

      def mismatch_reason(action, context)
        ownership_reason(action) ||
          (:action_inactive unless action.active?) ||
          scope_reason(action, context) ||
          template_reason(action, context)
      end

      def ownership_reason(action)
        return unless action.personal?
        return :not_owner unless action.user_id == user.id

        :user_defined_disabled unless self.class.user_defined_allowed?
      end

      def template_reason(action, context)
        :template_missing if action.injects_type_template? && context.description? && context.template.blank?
      end

      def scope_reason(action, context)
        if action.everywhere?
          nil
        elsif action.work_package_comments?
          :area_mismatch unless context.comments?
        else
          work_package_type_reason(action, context)
        end
      end

      def work_package_type_reason(action, context)
        return :context_required if context.type.nil?
        return :area_mismatch unless context.description?

        :type_mismatch if action.specific_work_package_types? && action.types.exclude?(context.type)
      end
    end
  end
end
