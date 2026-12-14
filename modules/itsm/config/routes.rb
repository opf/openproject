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
    namespace "admin" do
      resource :settings, only: %i[show update] do
        post :enable_helpdesk
        get :edit_server_configuration
        get :close_server_configuration
      end

      resources :mail_servers, only: %i[] do
        resource :health_status_report, controller: "health_status", only: %i[show create] do
          post :create_health_status_report
        end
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
