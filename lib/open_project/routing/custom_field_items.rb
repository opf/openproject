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

module OpenProject
  module Routing
    # Plugins draw their routes with a separate mapper, which does not know the concerns of the core routes.
    class CustomFieldItems
      def call(mapper, options = {})
        mapper.resources :items, controller: options.fetch(:controller) do
          mapper.member do
            mapper.get :change_parent, action: :change_parent_dialog
            mapper.post :change_parent, action: :change_parent
            mapper.get :delete, action: :deletion_dialog
            mapper.get :item_actions
            mapper.post :move
            mapper.get :new_child, action: :new
            mapper.post :new_child, action: :create
          end
        end
      end
    end
  end
end
