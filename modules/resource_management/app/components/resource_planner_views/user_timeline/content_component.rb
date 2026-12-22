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

module ResourcePlannerViews::UserTimeline
  class ContentComponent < ApplicationComponent
    include ResourcePlannerViews::Timeline::Content

    def initialize(view:, project:, resource_planner:)
      super

      @view = view
      @project = project
      @resource_planner = resource_planner
    end

    private

    def users
      @users ||= @view.results.to_a
    end

    def timeline_test_selector
      "resource-user-timeline"
    end

    def timeline_empty?
      users.empty?
    end

    def timeline_feed_values
      {
        "resources-url" => planner_view_user_timeline_resources_path(@resource_planner, @view, format: :json),
        "events-url" => planner_view_user_timeline_events_path(@resource_planner, @view, format: :json),
        # A date-range selection on a user row pre-fills that user (principal) on
        # the new-allocation dialog.
        "selection-param" => "principal_id",
        # Each row shows the user's utilization for the visible period.
        "refetch-resources-on-navigate" => true
      }
    end

    def blank_description
      key = @view.manually_picked? ? "manual_description" : "description"
      t("resource_management.user_timeline.blank.#{key}")
    end

    def add_user_path
      new_planner_view_user_path(@resource_planner, @view)
    end
  end
end
