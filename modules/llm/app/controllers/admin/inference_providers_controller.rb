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
  class InferenceProvidersController < ApplicationController
    include OpTurbo::ComponentStream

    layout "admin"
    menu_item :llm_connection

    before_action :require_feature
    before_action :require_admin
    before_action :require_features_enabled
    before_action :find_inference_provider, except: %i[new create status]

    def new
      @inference_provider = InferenceProvider.new
    end

    def status
      providers = InferenceProvider.by_title
      return head :no_content if params[:reference] == Llm::ProviderActivity.new(providers).reference

      replace_via_turbo_stream(component: LlmConnections::InferenceProviders::BoxComponent.new(inference_providers: providers))
      respond_with_turbo_streams
    end

    def edit; end

    def create
      result = ::InferenceProviders::CreateService
                 .new(user: current_user)
                 .call(inference_provider_params(%i[title api_format base_url api_key]))

      respond_to_save(result, notice: t(:notice_successful_create), failure: :new)
    end

    def update
      result = ::InferenceProviders::UpdateService
                 .new(user: current_user, model: @inference_provider)
                 .call(inference_provider_params(%i[title api_format api_key save_unverified]))

      respond_to_save(result, notice: t(:notice_successful_update), failure: :edit)
    end

    def deletion_dialog
      respond_with_dialog LlmConnections::InferenceProviders::DeleteDialogComponent.new(@inference_provider)
    end

    def destroy
      result = ::InferenceProviders::DeleteService
                 .new(user: current_user, model: @inference_provider)
                 .call

      if result.success?
        redirect_with(notice: t(:notice_successful_delete))
      else
        redirect_with(error: result.errors.full_messages)
      end
    end

    def delete_api_key_dialog
      respond_with_dialog LlmConnections::InferenceProviders::DeleteApiKeyDialogComponent.new(
        @inference_provider, back_url: params[:back_url]
      )
    end

    def delete_api_key
      @inference_provider.remove_api_key!

      flash[:notice] = t(".success")
      redirect_back_or_default(llm_connection_path, status: :see_other)
    end

    private

    def require_feature
      render_404 unless OpenProject::FeatureDecisions.llm_connection_active?
    end

    def require_features_enabled
      redirect_with(notice: t("admin.llm_connections.disabled_notice")) unless Setting.llm_features_enabled?
    end

    def find_inference_provider
      @inference_provider = InferenceProvider.find(params.expect(:id))
    end

    def respond_to_save(result, notice:, failure:)
      return redirect_with(notice:) if result.success?

      @inference_provider = result.result
      footer = LlmConnections::InferenceProviders::FormFooterComponent.new(@inference_provider)

      if footer.save_anyway?
        # Only the footer changes, so the fields keep what was typed, the key
        # included, which no re-render could give back.
        replace_via_turbo_stream(component: footer)
        respond_with_turbo_streams(status: :unprocessable_content) do |format|
          format.html { render failure, status: :unprocessable_content }
        end
      else
        render failure, status: :unprocessable_content
      end
    end

    def redirect_with(**flashes)
      flashes.each { |type, message| flash[type] = message }

      redirect_to llm_connection_path, status: :see_other
    end

    # A blank API key is dropped: the form never renders a stored key, so a
    # blank field means none was typed. Removing a key has its own action.
    def inference_provider_params(attributes)
      permitted = params.expect(inference_provider: attributes)
      permitted.delete(:api_key) if permitted[:api_key].blank?
      permitted
    end
  end
end
