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
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

Rails.application.routes.draw do
  namespace "itsm" do
    resource :service_portal, controller: :service_portal, only: :show
    get "service_requests/:id/request", to: "service_portal#new", as: :new_service_request
    post "service_requests/:id/review", to: "service_portal#review", as: :review_service_request
    post "service_requests/:id/submit", to: "service_portal#create", as: :create_service_request
    get "service_requests/receipt/:token", to: "service_portal#receipt", as: :service_request_receipt

    namespace "admin" do
      resource :service_portal, controller: :service_portal, only: %i[show update]
      resources :request_forms, only: %i[new create edit update destroy]

      resource :settings, only: %i[show update] do
        post :enable_helpdesk
        get :edit_server_configuration
        get :close_server_configuration
      end
    end
  end

  resources :projects, only: %i[] do
    namespace :settings do
      resource :helpdesk, controller: "/itsm/project_settings/helpdesk", only: %i[show] do
        post :create_incoming_mailbox
        post :create_outgoing_mailbox
      end
    end
  end
end
