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

module Backlogs::Concerns
  module ContainerLoading
    extend ActiveSupport::Concern

    def load_container_data
      load_sprint_data
      load_backlog_data
    end

    def load_sprint_data
      @sprints = filtered_sprints_for(@project)
      # Not just @sprints.select(&:active?): a sprint's owning project may have
      # another active sprint that isn't shared with (and is thus invisible to)
      # @project, which would still block starting a sprint it owns.
      @active_sprints = Sprint.active.where(project_id: @sprints.map(&:project_id).uniq)
      @work_packages_by_sprint_id = backlog_query_builder
                                      .build_sprint_work_packages(sprint_ids: @sprints.pluck(:id))
                                      .includes(:type, :status, :assigned_to, :priority, :parent)
                                      .order_by_position
                                      .group_by(&:sprint_id)
    end

    def load_backlog_data
      @backlog_buckets = filtered_buckets_for(@project)

      bucket_ids = @backlog_buckets.pluck(:id)
      virtual_inbox = backlog_filters.show_inbox? && backlog_filters.virtual_inbox?
      show_inbox = backlog_filters.show_inbox? && !virtual_inbox

      @work_packages_by_backlog_id = backlog_items(bucket_ids:, show_inbox:).group_by(&:backlog_bucket_id)
      load_virtual_inbox if virtual_inbox
    end

    private

    def load_virtual_inbox
      @inbox_ids = inbox_scope.pluck(:id) if batch_selection_allowed?(@project)
      @work_packages_by_backlog_id[nil] = inbox_page(0)
    end

    def backlog_items(bucket_ids:, show_inbox:)
      backlog_query_builder
        .build_backlog_work_packages(bucket_ids:, show_inbox:)
        .includes(:type, :status, :assigned_to, :priority, :parent)
    end

    def inbox_page(offset)
      page_size = OpPrimer::VirtualListComponent::PAGE_SIZE
      inbox_scope.includes(:type, :status, :assigned_to, :priority, :parent)
                 .paginate(page: (offset / page_size) + 1, per_page: page_size, total_entries: @inbox_ids&.size)
    end

    def inbox_scope
      @inbox_scope ||= backlog_query_builder.build_backlog_work_packages(bucket_ids: [], show_inbox: true)
    end

    def backlog_query_builder
      @backlog_query_builder ||= Backlogs::BacklogQueryBuilder.new(project: @project, user: current_user, params:)
    end
  end
end
