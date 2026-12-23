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
  class SubjectSuggestionsController < ApplicationController
    include AI::TextActionsFeature

    CONTEXT_KEYS = %i[work_package_id project_id type_id].freeze

    before_action :require_login
    before_action :require_ai_text_actions_feature
    authorization_checked! :show, :create
    before_action :resolve_context

    def show
      generator.available? ? head(:no_content) : head(:unprocessable_content)
    end

    def create
      call = generator.call

      if call.success?
        render json: { subject: call.result }
      else
        render json: { error: call.message }, status: :unprocessable_content
      end
    end

    private

    attr_reader :context

    def generator
      @generator ||= AI::SubjectSuggestions::Generate.new(context:, form_values:)
    end

    def form_values
      permitted_params.slice(:description, :custom_fields).to_h
    end

    def resolve_context
      return head(:bad_request) unless context_ids.key?(:work_package_id) || context_ids.key?(:project_id)

      call = AI::TextTransforms::ResolveContext.new(user: current_user).call(**context_ids)
      return head(failure_status(call)) if call.failure?

      @context = with_form_type(call.result)
      head(:not_found) unless @context
    end

    def failure_status(call)
      call.errors.any? { |error| error.type == :error_not_found } ? :not_found : :forbidden
    end

    def with_form_type(resolved)
      return resolved unless resolved.work_package && context_ids[:type_id]

      type = resolved.project.enabled_types.find_by(id: context_ids[:type_id])
      type && AI::TextTransforms::Context.new(work_package: resolved.work_package, project: resolved.project, type:)
    end

    def context_ids
      @context_ids ||= permitted_params.slice(*CONTEXT_KEYS).to_h.symbolize_keys.compact_blank
    end

    def permitted_params
      @permitted_params ||= params.permit(*CONTEXT_KEYS, :description, custom_fields: {})
    end
  end
end
