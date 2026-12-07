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
    class PaneParamsContract < DryApplicationContract
      SCOPES = %w[document selection].freeze
      CONTEXT_KEYS = %i[work_package_id project_id type_id area].freeze
      KEYS = %i[request_id scope work_package_id project_id type_id area after state action_id input retry_of instruction
                rerun_of].freeze

      config.messages.namespace = :ai_text_transform_pane

      params do
        required(:request_id).filled(:string, :uuid_v4?)
        required(:scope).filled(:string, included_in?: SCOPES)
        optional(:work_package_id).maybe(:integer, gt?: 0)
        optional(:project_id).maybe(:integer, gt?: 0)
        optional(:type_id).maybe(:integer, gt?: 0)
        optional(:area).maybe(:string, included_in?: [Context::COMMENTS])
        optional(:after).maybe(:integer, gteq?: 0)
        optional(:state).maybe(:string, included_in?: ResultPaneState::STATES)
        optional(:action_id).maybe(:integer, gt?: 0)
        optional(:input).maybe(:string, max_size?: AI::TextTransformRun::MAX_INPUT_LENGTH)
        optional(:retry_of).maybe(:string, :uuid_v4?)
        optional(:instruction).maybe(:string, max_size?: AI::TextTransformRun::MAX_INSTRUCTION_LENGTH)
        optional(:rerun_of).maybe(:string, :uuid_v4?)
      end

      rule(:project_id, :work_package_id) do
        key(:project_id).failure(:with_work_package) if values[:project_id] && values[:work_package_id]
      end

      rule(:area, :work_package_id) do
        key(:area).failure(:without_work_package) if values[:area] && !values[:work_package_id]
      end

      rule(:type_id, :project_id) do
        key(:type_id).failure(:without_project) if values[:type_id].nil? != values[:project_id].nil?
      end

      rule(:retry_of, :action_id, :input, :instruction, :rerun_of) do
        if values[:retry_of] && values.to_h.values_at(:action_id, :input, :instruction, :rerun_of).any?
          key(:retry_of).failure(:with_action)
        end
      end

      rule(:instruction) do
        key.failure(:blank) if key? && value.to_s.strip.empty?
      end

      rule(:instruction, :action_id) do
        key(:instruction).failure(:with_action) if values[:instruction] && values[:action_id]
      end

      rule(:rerun_of, :instruction, :input) do
        next unless values[:rerun_of]

        key(:rerun_of).failure(:without_instruction) unless values[:instruction]
        key(:rerun_of).failure(:with_input) if values[:input]
      end
    end
  end
end
