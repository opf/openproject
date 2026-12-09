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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Repositories
  module Admin
    class DeployTargetsController < ApplicationController
      include OpTurbo::ComponentStream

      layout "admin"

      before_action :require_admin
      before_action :find_provider
      before_action :find_deploy_target, only: %i[confirm_destroy destroy]

      menu_item :repository_providers

      def index
        @deploy_targets = @provider.deploy_targets.order(:name)
      end

      def new
        respond_with_dialog DeployTargets::CreateDialogComponent.new(Repositories::DeployTarget.new(provider: @provider))
      end

      def create
        service_result = Repositories::DeployTargets::CreateService
          .new(user: current_user)
          .call(deploy_target_params.merge(provider: @provider))

        if service_result.success?
          flash[:notice] = I18n.t(:notice_successful_create)
          redirect_to admin_settings_repository_provider_deploy_targets_path(@provider), status: :see_other
        else
          update_via_turbo_stream(component: DeployTargets::FormComponent.new(service_result.result))
          respond_with_turbo_streams(status: :unprocessable_content)
        end
      end

      def confirm_destroy
        respond_with_dialog DeployTargets::DestroyConfirmationDialogComponent.new(@deploy_target)
      end

      def destroy
        service_result = Repositories::DeployTargets::DeleteService
          .new(user: current_user, model: @deploy_target)
          .call

        service_result.on_success { flash[:notice] = I18n.t(:notice_successful_delete) }
        service_result.on_failure { flash[:error] = service_result.errors.full_messages }

        redirect_to admin_settings_repository_provider_deploy_targets_path(@provider), status: :see_other
      end

      private

      def find_provider
        @provider = Repositories::Provider.find(params.expect(:repository_provider_id))
        render_404 unless OpenProject::FeatureDecisions.deploy_targets_active? && @provider.supports_deploy_targets?
      end

      def find_deploy_target
        @deploy_target = @provider.deploy_targets.find(params.expect(:id))
      end

      def deploy_target_params
        params.expect(repositories_deploy_target: %i[name url repository api_key]).to_h.symbolize_keys
      end
    end
  end
end
