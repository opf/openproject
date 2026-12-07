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
    module ManagesTextActions
      extend ActiveSupport::Concern

      included do
        include OpTurbo::ComponentStream
        include AI::TextActionsFeature
        include SortableLists::DropRequestValidation

        configure_drop_request list_type: AI::TextAction::SORTABLE_LIST_TYPE, list_id_scoped: false
      end

      def index
        @text_actions = ordered_text_actions
      end

      def new
        @text_action = build_text_action
      end

      def edit; end

      def create
        result = AI::TextActions::CreateService
                   .new(user: current_user, model: build_text_action)
                   .call(text_action_params)

        result.on_failure do
          @text_action = result.result
          stream_form_component do |format|
            format.html { render :new, status: :unprocessable_content }
          end
        end

        result.on_success do
          flash[:notice] = t(:notice_successful_create)
          redirect_to action: :index
        end
      end

      def update
        result = AI::TextActions::UpdateService
                   .new(user: current_user, model: @text_action)
                   .call(text_action_params)

        result.on_failure do
          stream_form_component do |format|
            format.html { render :edit, status: :unprocessable_content }
          end
        end

        result.on_success do
          flash[:notice] = t(:notice_successful_update)
          redirect_to action: :index
        end
      end

      def deletion_dialog
        respond_with_dialog Admin::TextActions::DeleteDialogComponent.new(@text_action)
      end

      def destroy
        result = AI::TextActions::DeleteService
                   .new(user: current_user, model: @text_action)
                   .call

        if result.success?
          flash[:notice] = t(:notice_successful_delete)
        else
          flash[:error] = result.errors.full_messages
        end

        redirect_to action: :index
      end

      def toggle
        if @text_action.update(active: boolean_param(:value))
          render json: {}, status: :ok
        else
          render json: {}, status: :unprocessable_content
        end
      end

      def enable_all
        set_all_active(true)
      end

      def disable_all
        set_all_active(false)
      end

      def drop
        moved = valid_drop_request? &&
          @text_action.move_after_anchor(drop_params[:prev_id], scope: text_actions_scope)

        if moved
          update_list_via_turbo_stream
          respond_with_turbo_streams
        else
          render_error_flash_message_via_turbo_stream(message: I18n.t(:error_invalid_list_move_anchor))
          respond_with_turbo_streams(status: :unprocessable_content)
        end
      end

      private

      def text_actions_scope
        raise SubclassResponsibilityError
      end

      def build_text_action
        raise SubclassResponsibilityError
      end

      def find_text_action
        @text_action = text_actions_scope.find(params.expect(:id))
      end

      def ordered_text_actions
        text_actions_scope.ordered.includes(:types)
      end

      def text_action_params
        params.expect(ai_text_action: [:label, :prompt, :usage_scope, :injects_type_template, { type_ids: [] }])
      end

      def boolean_param(key)
        ActiveRecord::Type::Boolean.new.cast(params[key])
      end

      def set_all_active(active)
        text_actions_scope.update_all(active:, updated_at: Time.current)

        update_list_via_turbo_stream
        respond_with_turbo_streams do |format|
          format.html { redirect_to action: :index }
        end
      end

      def update_list_via_turbo_stream
        update_via_turbo_stream(component: text_actions_list_component(ordered_text_actions), method: :morph)
      end

      def text_actions_list_component(text_actions)
        Admin::TextActions::IndexComponent.new(text_actions:, personal: personal_text_actions?)
      end

      def personal_text_actions?
        false
      end

      def stream_form_component(&)
        update_via_turbo_stream(component: Admin::TextActions::FormComponent.new(@text_action))
        respond_with_turbo_streams(&)
      end
    end
  end
end
