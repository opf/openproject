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

module Planner
  class OpenTodos < View
    Bucket = Data.define(:name, :work_packages)

    def buckets
      @buckets ||= Placement::BUCKETS.map { |name| Bucket.new(name:, work_packages: by_bucket.fetch(name, [])) }
    end

    def deferred
      @deferred ||= by_bucket.fetch(Placement::DEFERRED, []).sort_by { [it.todo_placement.deferred_until, it.id] }
    end

    private

    def by_bucket
      @by_bucket ||= work_packages.group_by { it.todo_placement&.bucket || Placement::BACKLOG }
    end

    def update_deferred
      Placement.defer_reminded(project, user:)
      Placement.release_deferred(project, user:)
    end

    def work_packages
      @work_packages ||= begin
        update_deferred
        project
          .work_packages
          .with_status_open
          .eager_load(:todo_placement)
          .preload(:status, :type, :project)
          .reorder(Placement.arel_table[:position].asc.nulls_first, id: :desc)
          .to_a
      end
    end
  end
end
