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
  class LlmModelsController < ApplicationController
    include OpTurbo::ComponentStream
    include PaginationHelper

    layout "admin"
    menu_item :llm_connection

    before_action :require_feature
    before_action :require_admin
    before_action :set_connection
    before_action :require_features_enabled
    before_action :require_provider, except: %i[index]
    before_action :set_provider, only: %i[index search refresh new create update_defaults refresh_defaults]

    def index
      return if @provider.nil?

      @query = ParamsToQueryService
                 .new(LlmModel, current_user, query_class: Queries::LlmModels::LlmModelQuery)
                 .call(params)
      @models = paginate_within_bounds(@query.results.where(inference_provider: @provider))
    end

    # Answers the sub-header's filter input, replacing just the table.
    def search
      index

      replace_via_turbo_stream(
        component: LlmConnections::ModelsTableComponent.new(rows: @models, provider: @provider)
      )
      turbo_streams << turbo_stream.push_state(llm_models_path(params.permit(:filters, :page, :per_page,
                                                                             :inference_provider_id)))

      respond_with_turbo_streams
    end

    def refresh
      result = ::LlmConnections::SyncModelsService.new(@provider).call

      flash[result.success? ? :notice : :error] = t(result.success? ? ".success" : ".failure")
      redirect_to list_path, status: :see_other
    end

    # Models an administrator enters by hand are necessary because not every
    # OpenAI-compatible server exposes a model list. A gateway may route
    # /v1/chat/completions and nothing else, in which case the operator knows the
    # model name and OpenProject cannot discover it.
    def new
      @llm_model = @provider.models.new
    end

    def edit
      @llm_model = LlmModel.find(params.expect(:id))
    end

    def create
      result = ::LlmModels::CreateService
                 .new(user: current_user)
                 .call(**llm_model_params, inference_provider: @provider)
      @llm_model = result.result

      respond_to_save(result, failure: :new)
    end

    def update
      @llm_model = LlmModel.find(params.expect(:id))
      result = ::LlmModels::UpdateService
                 .new(user: current_user, model: @llm_model)
                 .call(**llm_model_params)

      respond_to_save(result, failure: :edit)
    end

    def delete_dialog
      llm_model = LlmModel.manual.find(params.expect(:id))
      return refuse_env_named_default(llm_model) if @connection.env_named_default?(llm_model)

      respond_with_dialog LlmConnections::DeleteModelDialogComponent.new(llm_model)
    end

    def destroy
      llm_model = LlmModel.manual.find(params.expect(:id))
      result = ::LlmModels::DeleteService.new(user: current_user, model: llm_model).call
      return refuse_env_named_default(llm_model) if configured_from_env?(result)

      flash_outcome(result, model: llm_model.external_id)
      redirect_to list_path(llm_model.inference_provider_id), status: :see_other
    end

    def update_defaults
      result = ::LlmConnections::UpdateService
                 .new(user: current_user, model: @connection)
                 .call(**default_model_params)

      result.on_success { flash[:notice] = t("admin.llm_models.defaults.success") }
      result.on_failure { flash[:error] = result.errors.full_messages.join(", ") }

      redirect_to list_path, status: :see_other
    end

    def refresh_defaults
      @connection.assign_attributes(default_model_params)

      update_via_turbo_stream(
        component: LlmConnections::DefaultModelsComponent.new(
          @connection,
          listed_provider: @provider,
          chat_provider_id: params.dig(:llm_connection, :default_chat_provider_id),
          embedding_provider_id: params.dig(:llm_connection, :default_embedding_provider_id)
        )
      )
      respond_with_turbo_streams
    end

    private

    def default_model_params
      params.expect(llm_connection: %i[default_chat_model_id default_embedding_model_id]).to_h.symbolize_keys
    end

    def set_connection
      @connection = LlmConnection.current
    end

    def set_provider
      return unless InferenceProvider.exists?

      @provider = if params[:inference_provider_id].present?
                    InferenceProvider.find(params.expect(:inference_provider_id))
                  else
                    InferenceProvider.by_title.first
                  end
    end

    def list_path(inference_provider_id = @provider.id)
      llm_models_path(inference_provider_id:)
    end

    def respond_to_save(result, failure:)
      return refuse_env_named_default(result.result) if configured_from_env?(result)

      if result.success?
        flash[:notice] = t(".success", model: result.result.external_id)
        redirect_to list_path(result.result.inference_provider_id), status: :see_other
      else
        render failure, status: :unprocessable_content
      end
    end

    def flash_outcome(result, model:)
      if result.success?
        flash[:notice] = t(".success", model:)
      else
        flash[:error] = result.errors.full_messages.join(", ")
      end
    end

    def configured_from_env?(result)
      result.errors.of_kind?(:base, :configured_from_env)
    end

    def refuse_env_named_default(llm_model)
      flash[:error] = t("admin.llm_models.configured_from_env")
      redirect_to list_path(llm_model.inference_provider_id), status: :see_other
    end

    # The flag gates the endpoints, not only the menu entry: an unfinished page
    # must not accept writes just because somebody knows the URL.
    def require_feature
      render_404 unless OpenProject::FeatureDecisions.llm_connection_active?
    end

    def require_features_enabled
      redirect_to_settings unless Setting.llm_features_enabled?
    end

    # Only the list has something to show without a provider.
    def require_provider
      redirect_to_settings unless InferenceProvider.exists?
    end

    def redirect_to_settings
      flash[:notice] = t("admin.llm_connections.disabled_notice")
      redirect_to llm_connection_path, status: :see_other
    end

    # external_id is accepted on create, and on update for manually added models.
    def llm_model_params
      params.expect(
        llm_model: [:external_id, :display_name, :admin_context_window, :embedding_vector_dimensions, :model_type,
                    *capability_param_names]
      ).to_h.symbolize_keys
    end

    def capability_param_names
      (Llm::Capabilities::CHAT + Llm::Capabilities::EMBEDDING_PARAMETERS).map { |capability| :"capability_#{capability}" }
    end
  end
end
