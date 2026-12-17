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

module WorkPackages
  module Categories
    class AssigneeConflictsController < ApplicationController
      include OpTurbo::ComponentStream

      before_action :find_project_by_project_id

      authorize_with_permission :view_work_packages

      def show
        respond_to do |format|
          format.json { render json: resolution_json }
          format.turbo_stream { respond_with_dialog(dialog_component) }
        end
      end

      private

      def conflict
        @conflict ||= AssigneeConflict.new(project: @project, category_ids:, assignee:)
      end

      def category_ids
        params.permit(category_ids: [])[:category_ids].to_a.compact_blank
      end

      def assignee
        return if params[:assignee_id].blank?

        Principal.visible(current_user).find_by(id: params[:assignee_id])
      end

      def resolution_json
        default_assignee = conflict.default_assignee

        {
          resolution: conflict.resolution,
          assignee: default_assignee && {
            id: default_assignee.id,
            name: default_assignee.name,
            href: API::V3::Utilities::PathHelper::ApiV3Path.user(default_assignee.id)
          }
        }
      end

      def dialog_component
        AssigneeConflictDialogComponent.new(conflict:, assignee:)
      end
    end
  end
end
