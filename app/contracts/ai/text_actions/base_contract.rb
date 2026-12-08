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
    class BaseContract < ::ModelContract
      include RequiresAdminGuard

      attribute :label
      attribute :prompt
      attribute :usage_scope
      attribute :injects_type_template
      attribute :result_mode
      attribute :temperature

      validate :temperature_within_model_range

      private

      def temperature_within_model_range
        return if model.temperature.nil? || !model.temperature_changed? || !model.temperature.finite?

        validate_temperature_for(AI::TextTransforms::Gateway.build.temperature_options)
      end

      def validate_temperature_for(options)
        case options.kind
        when :range then validate_temperature_range(options)
        when :free_text then validate_temperature_check unless model.temperature.negative?
        when :unsupported then errors.add(:temperature, :not_allowed)
        end
      end

      def validate_temperature_check
        check = AI::TextTransforms::Gateway.build.check_temperature(model.temperature)
        return if check.accepted?

        return errors.add(:temperature, :rejected) if check.rejected?

        errors.add(:temperature, :unchecked, reason: check.reason_message)
      end

      def validate_temperature_range(options)
        return if (options.min..options.max).cover?(model.temperature)

        errors.add(:temperature, :out_of_range, min: options.min, max: options.max)
      end
    end
  end
end
