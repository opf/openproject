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
  get "planner", to: "planner/views#show", defaults: { view: "open" }, as: :planner
  get "planner/:view",
      to: "planner/views#show",
      constraints: { view: Regexp.union(Planner::Views.names - [Planner::Views.default.name]) },
      as: :planner_view

  get "planner/space/:module",
      to: "planner/spaces#show",
      constraints: { module: /boards|meetings|documents|wiki/ },
      as: :planner_space

  namespace :planner do
    resource :menu, only: :show
    resources :work_package_todos, only: :index, path: "work_packages/:work_package_id/todos" do
      get :count, on: :collection
    end
    resources :tasks, only: %i[create update destroy] do
      patch :move, on: :member
      put :drop, on: :member
      patch :defer, on: :member
      get :defer_dialog, on: :member
      get :edit_dialog, on: :member
      patch :details, on: :member
      get :new_dialog, on: :collection
    end
    resources :text_todos, only: %i[show create update]

    resources :discussions, only: %i[index show create update destroy] do
      get :mentionables, on: :collection

      member do
        patch :resolve
        post :comment
        post :pin
        delete :pin, action: :unpin
        delete "shares/:user_id", action: :unshare, as: :share
      end
    end
  end
end
