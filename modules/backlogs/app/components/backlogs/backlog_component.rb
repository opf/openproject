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
  class BacklogComponent < ApplicationComponent
    include Primer::AttributesHelper
    include CommonHelper

    attr_reader :work_packages_by_backlog_id, :buckets, :project, :current_user

    def initialize(buckets:,
                   work_packages_by_backlog_id:,
                   project:,
                   inbox_ids: nil,
                   current_user: User.current)
      super()

      @work_packages_by_backlog_id = work_packages_by_backlog_id
      @buckets = buckets
      @inbox_ids = inbox_ids
      @project = project
      @current_user = current_user
    end

    private

    def total
      @total ||= begin
        count = buckets.sum { |bucket| work_packages_for(bucket).count }
        count += inbox_count if backlog_filters.show_inbox?
        count
      end
    end

    def inbox_count
      backlog_filters.virtual_inbox? ? work_packages_for_inbox.total_entries : work_packages_for_inbox.count
    end

    def inbox_toggle_path
      options = backlog_filter_params.except(:virtual_inbox)
      options[:virtual_inbox] = "1" unless backlog_filters.virtual_inbox?
      project_backlogs_backlog_path(project, options)
    end

    def work_packages_for_inbox
      work_packages_by_backlog_id[nil] || []
    end

    def work_packages_for(bucket)
      work_packages_by_backlog_id[bucket.id] || []
    end
  end
end
