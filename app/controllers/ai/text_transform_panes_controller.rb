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
  class TextTransformPanesController < ApplicationController
    include OpTurbo::ComponentStream
    include AI::TextActionsFeature

    ACCEPTED_EVENT = "op-dispatched:ai-text-transform:accepted"
    CLOSED_EVENT = "op-dispatched:ai-text-transform:closed"
    ACTIONS_CHANGED_EVENT = "op-dispatched:ai-text-actions:changed"
    PANE = AI::TextTransforms::ResultPaneComponent

    before_action :require_login
    before_action :require_ai_text_actions_feature
    authorization_checked! :create, :show, :destroy, :apply, :cancel, :compose, :stop, :save_action
    before_action :validate_pane_params, except: %i[destroy cancel]
    before_action :find_run, only: %i[show apply cancel stop save_action]
    before_action :find_retried_run, :find_rerun_source, only: :create
    before_action :resolve_context, only: %i[create apply compose stop save_action]

    def show
      run.fail_if_stalled!
      return head(:no_content) if unchanged? || (run.cancelled? && run.instruction?)

      run.cancelled? ? close_pane : update_sections
      respond_with_turbo_streams unless performed?
    end

    def create
      append_to_body_via_turbo_stream(component: PANE.new(pane: start_run))

      respond_with_turbo_streams
    end

    def compose
      append_to_body_via_turbo_stream(component: PANE.new(pane: composing_pane))

      respond_with_turbo_streams
    end

    def stop
      return head(:unprocessable_content) unless run.instruction?

      run.request_cancel!
      update_sections_of(stopped_pane, sections: [PANE::Instruction, PANE::Body, PANE::Footer])

      respond_with_turbo_streams
    end

    def save_action
      return head(:unprocessable_content) unless run.instruction? && run.succeeded?
      return head(:forbidden) unless AI::TextTransforms::Availability.user_defined_allowed?

      call = AI::TextActions::SaveInstructionService.new(user: current_user, run:).call
      return head(:unprocessable_content) if call.failure?

      announce_saved_action(call.result)
      respond_with_turbo_streams
    end

    def destroy
      own_runs.find_by(uuid: params[:uuid])&.request_cancel!
      close_pane

      respond_with_turbo_streams
    end

    def apply
      return head(:unprocessable_content) unless run.succeeded?

      text = pane_for(run).applicable_text
      dispatch_event_via_turbo_stream(ACCEPTED_EVENT, detail: { requestId: request_id, scope: pane_params[:scope], text: })

      respond_with_turbo_streams
    end

    def cancel
      run.request_cancel!

      head :no_content
    end

    private

    attr_reader :run, :retried_run, :rerun_source

    def own_runs
      AI::TextTransformRun.where(user: current_user)
    end

    def find_run
      @run = own_runs.find_by(uuid: params[:uuid])
      head :not_found unless run
    end

    def find_retried_run
      return unless pane_params[:retry_of]

      @retried_run = own_runs.failed.find_by(uuid: pane_params[:retry_of])
      head :not_found unless retried_run
    end

    def find_rerun_source
      return unless pane_params[:rerun_of]

      @rerun_source = own_runs.where.not(instruction: nil).find_by(uuid: pane_params[:rerun_of])
      head :not_found unless rerun_source
    end

    def pane_params
      @pane_params ||= pane_contract.call(params.permit(*AI::TextTransforms::PaneParamsContract::KEYS).to_h)
    end

    def pane_contract
      AI::TextTransforms::PaneParamsContract.new
    end

    def validate_pane_params
      head :bad_request if pane_params.failure?
    end

    def request_id
      pane_params[:request_id] unless pane_params.error?(:request_id)
    end

    def unchanged?
      return false if run.events_after(pane_params[:after]).exists?

      seen_state = pane_params[:state]
      seen_state ? seen_state == pane_for(run).state : !run.terminal?
    end

    def context
      @context || AI::TextTransforms::Context.none
    end

    def resolve_context
      call = AI::TextTransforms::ResolveContext.new(user: current_user).call(**context_ids)
      return @context = call.result if call.success?

      head(call.errors.any? { |error| error.type == :error_not_found } ? :not_found : :forbidden)
    end

    def context_ids
      pane_params.to_h.slice(*AI::TextTransforms::PaneParamsContract::CONTEXT_KEYS).compact
    end

    def start_run
      source = run_source
      rerun_source&.request_cancel!
      call = AI::TextTransforms::CreateRun.new(user: current_user, context:, **source).call
      call.success? ? pane_for(call.result) : rejected_pane(call.errors, source[:action], instruction: source[:instruction])
    end

    def run_source
      return retried_source if retried_run
      return { instruction: pane_params[:instruction], content: rerun_source.input } if rerun_source

      requested_source.merge(content: pane_params[:input].to_s)
    end

    def retried_source
      { action: retried_run.action, instruction: retried_run.instruction, content: retried_run.input }
    end

    def requested_source
      return { instruction: pane_params[:instruction] } if pane_params[:instruction]

      { action: AI::TextAction.visible_to(current_user).find_by(id: pane_params[:action_id]) }
    end

    def composing_pane
      if !AI::TextTransforms::Availability.new(user: current_user).instructions.available?
        rejected_message(I18n.t("activerecord.errors.models.ai/text_transform_run.attributes.base.instruction_not_available"))
      elsif pane_params[:input].blank?
        rejected_message(I18n.t("ai.text_transform.pane.input_blank"))
      else
        AI::TextTransforms::ResultPaneState.composing(input: pane_params[:input], **pane_identity)
      end
    end

    def announce_saved_action(action)
      update_sections_of(pane_for(run.reload), sections: [PANE::Instruction])
      render_live_region_update_message(message: I18n.t("ai.text_transform.pane.saved_as", label: action.label))
      dispatch_event_via_turbo_stream(ACTIONS_CHANGED_EVENT)
    end

    def stopped_pane
      return pane_for(run) if run.terminal? && !run.cancelled?

      AI::TextTransforms::ResultPaneState.composing(instruction: run.instruction, source_run: run, **pane_identity)
    end

    def pane_identity
      { scope: pane_params[:scope], request_id:, context: }
    end

    def pane_for(pane_run)
      AI::TextTransforms::ResultPaneState.new(run: pane_run, scope: pane_params[:scope], request_id:, context:)
    end

    def rejected_pane(errors, action, instruction: nil)
      AI::TextTransforms::ResultPaneState.rejected(message: errors.full_messages.first,
                                                   label: action&.label.to_s,
                                                   instruction:,
                                                   **pane_identity)
    end

    def rejected_message(message)
      AI::TextTransforms::ResultPaneState.rejected(message:, label: "", instruction: "", **pane_identity)
    end

    def update_sections
      resolve_context
      return if performed?

      pane = pane_for(run)
      sections = [PANE::Body, PANE::Footer]
      sections.unshift(PANE::Instruction) if pane.instruction_pane? && pane_params[:state] != pane.state
      update_sections_of(pane, sections:)
    end

    def update_sections_of(pane, sections:)
      sections.each { |section| update_via_turbo_stream(component: section.new(pane:)) }
    end

    def close_pane
      remove_via_turbo_stream(component: AI::TextTransforms::ResultPaneComponent.new(pane: nil))
      dispatch_event_via_turbo_stream(CLOSED_EVENT, detail: { requestId: request_id }) if request_id
    end
  end
end
