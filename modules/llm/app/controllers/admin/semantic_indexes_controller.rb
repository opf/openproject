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

module Admin
  class SemanticIndexesController < ApplicationController
    include OpTurbo::ComponentStream

    layout "admin"
    menu_item :semantic_search

    before_action :require_feature
    before_action :require_admin
    before_action :require_available

    guard_enterprise_feature(Llm::WorkPackages::SemanticSearch::ENTERPRISE_FEATURE) do
      redirect_to semantic_search_path, status: :see_other
    end

    before_action :find_semantic_index,
                  only: %i[edit_dialog update deletion_dialog destroy
                           toggle_automatic_indexing activation_dialog activate]

    def new_dialog
      respond_with_dialog LlmConnections::SemanticIndexes::DialogComponent.new(SemanticIndex.new)
    end

    def edit_dialog
      respond_with_dialog LlmConnections::SemanticIndexes::DialogComponent.new(@semantic_index)
    end

    def create
      result = ::SemanticIndexes::CreateService
                 .new(user: current_user)
                 .call(semantic_index_params)

      respond_to_save(result, notice: t(:notice_successful_create))
    end

    def update
      result = ::SemanticIndexes::UpdateService
                 .new(user: current_user, model: @semantic_index)
                 .call(semantic_index_params)

      respond_to_save(result, notice: t(:notice_successful_update))
    end

    def refresh_form
      semantic_index = params[:id] ? SemanticIndex.find(params.expect(:id)) : SemanticIndex.new
      assign_choice(semantic_index)

      # Turbo moves focus to an autofocus field after a stream replaced the
      # focused one, which would pull the administrator away from the model select.
      update_via_turbo_stream(
        component: LlmConnections::SemanticIndexes::FormComponent.new(semantic_index, autofocus: false, picked_provider_id:)
      )
      respond_with_turbo_streams
    end

    def deletion_dialog
      respond_with_dialog LlmConnections::SemanticIndexes::DeleteDialogComponent.new(@semantic_index)
    end

    def destroy
      result = ::SemanticIndexes::DeleteService
                 .new(user: current_user, model: @semantic_index)
                 .call

      if result.success?
        flash[:notice] = t(:notice_successful_delete)
      else
        flash[:error] = result.errors.full_messages
      end

      redirect_to semantic_search_path, status: :see_other
    end

    def toggle_automatic_indexing
      result = ::SemanticIndexes::ToggleAutomaticIndexingService
                 .new(user: current_user, model: @semantic_index)
                 .call

      if result.success?
        state = @semantic_index.automatic_updates? ? :enabled : :disabled
        flash[:notice] = t(".#{state}", title: @semantic_index.title)
      else
        flash[:error] = result.message
      end

      redirect_to semantic_search_path, status: :see_other
    end

    def activation_dialog
      respond_with_dialog LlmConnections::SemanticIndexes::ActivateDialogComponent.new(
        @semantic_index, current: SemanticIndex.active
      )
    end

    def activate
      result = ::SemanticIndexes::ActivateService
                 .new(user: current_user, model: @semantic_index)
                 .call

      if result.success?
        flash[:notice] = t(".success", title: @semantic_index.title)
      else
        flash[:error] = result.message
      end

      redirect_to semantic_search_path, status: :see_other
    end

    def status
      box = LlmConnections::SemanticIndexes::BoxComponent.new

      if params[:reference] == box.reference
        box.indexing_semantic_indexes.each do |semantic_index|
          update_via_turbo_stream(component: LlmConnections::SemanticIndexes::StatusComponent.new(semantic_index))
        end
      else
        replace_via_turbo_stream(component: box, method: :morph)
      end

      respond_with_turbo_streams
    end

    private

    def detect_dimensions(llm_model)
      return if llm_model.nil? || dimensions_known?(llm_model)

      LlmConnections::DetectCapabilitiesService.new(llm_model.inference_provider).detect_dimensions(llm_model.external_id)
    end

    def dimensions_known?(llm_model)
      case llm_model.custom_dimensions_state
      when "supported" then true
      when "unsupported" then llm_model.dimensions.present?
      else false
      end
    end

    def respond_to_save(result, notice:)
      result.on_success do
        flash[:notice] = notice
        redirect_to semantic_search_path, status: :see_other
      end

      result.on_failure do
        update_via_turbo_stream(
          component: LlmConnections::SemanticIndexes::FormComponent.new(result.result, picked_provider_id:),
          status: :unprocessable_content
        )
        respond_with_turbo_streams
      end
    end

    def require_feature
      render_404 unless OpenProject::FeatureDecisions.llm_connection_active? &&
                        OpenProject::FeatureDecisions.semantic_search_active?
    end

    def require_available
      return if LlmConnection.available?

      flash[:notice] = t("admin.llm_connections.disabled_notice")
      redirect_to llm_connection_path, status: :see_other
    end

    def find_semantic_index
      @semantic_index = SemanticIndex.find(params.expect(:id))
    end

    def picked_provider_id = params.dig(:semantic_index, :provider_id)

    def assign_choice(semantic_index)
      semantic_index.assign_attributes(semantic_index_params)
      semantic_index.llm_model = LlmConnections::ModelChoice.new(semantic_index.llm_model_id, picked_provider_id).model
      detect_dimensions(semantic_index.llm_model)
      return if semantic_index.persisted?

      semantic_index.prefill_from_model(previous: LlmModel.find_by(id: params.dig(:semantic_index, :prefilled_from_model_id)))
    end

    def semantic_index_params
      params.expect(semantic_index: %i[title
                                       description
                                       llm_model_id
                                       embedding_vector_dimensions
                                       context_token_length
                                       batch_size
                                       automatic_updates])
    end
  end
end
