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

module Backlogs
  class BacklogController < BaseController
    include ::WorkPackages::WithSplitView
    include Backlogs::Concerns::ContainerLoading

    current_menu_item %i[show details] do
      :backlog
    end

    before_action :redirect_legacy_filter_params, only: %i[show details]
    before_action :build_backlog_query, only: %i[show details]

    def show
      case turbo_frame_request_id
      when "backlogs_container"
        load_container_data

        render partial: "backlogs/backlog/backlog_list", layout: false
      else
        render "backlogs/backlog/show"
      end
    end

    def inbox
      offset = Integer(params[:offset], exception: false)
      return head :bad_request unless valid_inbox_offset?(offset)
      return head :not_found unless backlog_filters.show_inbox?

      set_inbox_version
      page = inbox_page(offset).load
      return head :no_content if page.empty?

      render Backlogs::VirtualInboxComponent.new(project: @project, page:, fragment: true), layout: false
    end

    def details
      if turbo_frame_request?
        render "work_packages/split_view", layout: false
      else
        load_container_data

        render "backlogs/backlog/show"
      end
    end

    private

    def valid_inbox_offset?(offset)
      offset&.between?(0, 2_147_483_647) && offset.multiple_of?(OpPrimer::VirtualListComponent::PAGE_SIZE)
    end

    def set_inbox_version
      keys = Backlogs::VirtualInboxComponent.keys_for(inbox_ids)
      response.headers[OpPrimer::VirtualListComponent::VERSION_HEADER] = OpPrimer::VirtualListComponent.version_of(keys)
    end

    def redirect_legacy_filter_params
      converted_legacy_params = request.query_parameters
                                    .slice("bucket_ids", "sprint_ids")
                                    .select { |_, ids| ids.is_a?(Array) }
                                    .transform_values(&:to_json)

      return if converted_legacy_params.empty?

      redirect_to action: action_name,
                  params: permitted_params.backlog_filters.merge(converted_legacy_params)
    end

    def build_backlog_query
      @backlog_query = backlog_query_builder.build
    end

    def split_view_base_route
      project_backlogs_backlog_path(@project, request.query_parameters)
    end
  end
end
