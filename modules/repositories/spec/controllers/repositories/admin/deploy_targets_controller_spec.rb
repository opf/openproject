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

require "spec_helper"

RSpec.describe Repositories::Admin::DeployTargetsController, with_flag: { deploy_targets: true } do
  render_views

  let(:admin) { create(:admin) }
  let(:provider) { create(:repository_github_provider) }

  before { login_as admin }

  describe "GET #index" do
    it "lists the deploy targets with their last detected deployment" do
      deploy_target = create(:repository_deploy_target, provider:, name: "Production", api_key: "secret-key")
      create(:repository_deploy_status_check, deploy_target:, deployed_at: Time.zone.local(2026, 12, 1, 12))

      get :index, params: { repository_provider_id: provider.id }

      expect(response).to be_successful
      expect(response.body).to include("Production", deploy_target.url, "12/01/2026")
      expect(response.body).not_to include("secret-key")
    end

    context "with a GitLab provider" do
      let(:provider) { create(:repository_provider) }

      it "responds with not found" do
        get :index, params: { repository_provider_id: provider.id }
        expect(response).to have_http_status(:not_found)
      end
    end

    context "without the feature flag", with_flag: { deploy_targets: false } do
      it "responds with not found" do
        get :index, params: { repository_provider_id: provider.id }
        expect(response).to have_http_status(:not_found)
      end
    end

    context "when not an admin" do
      let(:admin) { create(:user) }

      it "is forbidden" do
        get :index, params: { repository_provider_id: provider.id }
        expect(response).to have_http_status(:forbidden)
      end
    end
  end

  describe "POST #create" do
    let(:params) { { name: "Production", url: "https://openproject.example.com/", repository: "owner/repo", api_key: "k" } }

    it "creates the deploy target and redirects to the list" do
      post :create, params: { repository_provider_id: provider.id, repositories_deploy_target: params }

      expect(provider.deploy_targets.sole).to have_attributes(type: "OpenProject", url: "https://openproject.example.com")
      expect(response).to redirect_to(admin_settings_repository_provider_deploy_targets_path(provider))
    end

    it "re-renders the form via turbo stream on errors" do
      post :create, params: { repository_provider_id: provider.id, repositories_deploy_target: params.merge(name: "") },
                    format: :turbo_stream

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(provider.deploy_targets).to be_empty
    end
  end

  describe "DELETE #destroy" do
    let!(:deploy_target) { create(:repository_deploy_target, provider:) }

    it "deletes the deploy target" do
      delete :destroy, params: { repository_provider_id: provider.id, id: deploy_target.id }

      expect(provider.deploy_targets).to be_empty
      expect(response).to redirect_to(admin_settings_repository_provider_deploy_targets_path(provider))
    end
  end
end
