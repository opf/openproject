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
  module TextActions
    class Paths
      def self.for(personal)
        new(personal ? "my" : "admin")
      end

      def initialize(namespace)
        @namespace = namespace
        @routes = OpenProject::StaticRouting::StaticUrlHelpers.new
      end

      def index = collection_path

      def new_action = collection_path(:new, singular: true)

      def enable_all = collection_path(:enable_all)

      def disable_all = collection_path(:disable_all)

      def show(text_action) = member_path(text_action)

      def edit(text_action) = member_path(text_action, :edit)

      def toggle(text_action) = member_path(text_action, :toggle)

      def deletion_dialog(text_action) = member_path(text_action, :deletion_dialog)

      def drop_template
        placeholder = "__id__"
        member_path(placeholder, :drop).sub(placeholder, "{id}")
      end

      private

      attr_reader :namespace, :routes

      def collection_path(action = nil, singular: false)
        routes.public_send([action, namespace, singular ? "text_action_path" : "text_actions_path"].compact.join("_"))
      end

      def member_path(text_action, action = nil)
        routes.public_send([action, namespace, "text_action_path"].compact.join("_"), text_action)
      end
    end
  end
end
