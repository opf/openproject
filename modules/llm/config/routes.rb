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

Rails.application.routes.draw do
  scope "admin" do
    resource :llm_connection, only: %i[show update], controller: "admin/llm_connections" do
      post :setup
    end

    resources :inference_providers, only: %i[create update destroy], controller: "admin/inference_providers" do
      collection do
        get :new_dialog, defaults: { format: :turbo_stream }
        get :status, defaults: { format: :turbo_stream }
      end

      member do
        get :edit_dialog, defaults: { format: :turbo_stream }
        get :deletion_dialog, defaults: { format: :turbo_stream }
        get :delete_api_key_dialog, defaults: { format: :turbo_stream }
        delete :api_key, action: :delete_api_key
      end

      resource :health_status_report, only: %i[show create], controller: "admin/llm_health_status" do
        post :check, defaults: { format: :turbo_stream }
      end
    end

    resources :llm_models, only: %i[index new create edit update destroy], controller: "admin/llm_models" do
      collection do
        get :search, defaults: { format: :turbo_stream }
        post :refresh
        patch :defaults, action: :update_defaults
        post :refresh_defaults, defaults: { format: :turbo_stream }
      end

      member do
        get :delete_dialog
      end
    end

    # Keyed by feature key rather than by record id: the binding is an attribute
    # of a registered feature, and a feature may not have a row yet.
    resources :llm_feature_bindings, only: %i[index update], controller: "admin/llm_feature_bindings" do
      member do
        post :refresh_form, defaults: { format: :turbo_stream }
      end
    end

    resource :semantic_search, only: %i[show], controller: "admin/semantic_searches"

    resources :semantic_indexes, only: %i[create update destroy], controller: "admin/semantic_indexes" do
      collection do
        get :new_dialog, defaults: { format: :turbo_stream }
        get :status, defaults: { format: :turbo_stream }
        post :refresh_form, defaults: { format: :turbo_stream }
      end

      member do
        get :edit_dialog, defaults: { format: :turbo_stream }
        get :deletion_dialog, defaults: { format: :turbo_stream }
        post :refresh_form, defaults: { format: :turbo_stream }
        post :toggle_automatic_indexing
        get :activation_dialog, defaults: { format: :turbo_stream }
        post :activate
      end
    end
  end
end
