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
  # Attaches a to-do to the one work package it is about, and to the discussion it was created from. Unlike a
  # Relation, which others see at least as an undisclosed entry on the work package, it is only ever shown to
  # the user it belongs to. Administrators are no exception.
  class TaskLink < ApplicationRecord
    self.table_name = "planner_task_links"

    belongs_to :user
    belongs_to :task, class_name: "WorkPackage"
    belongs_to :work_package
    belongs_to :discussion, optional: true

    has_one :text_anchor, inverse_of: :task_link, dependent: :delete

    validates :task_id, uniqueness: true

    def self.accessible_to(user)
      where(user:)
        .where(task_id: WorkPackage.visible(user).where(project_id: Project.personal_workspaces.select(:id)).select(:id))
    end

    def self.with_visible_text(user)
      accessible_to(user)
        .where(work_package_id: WorkPackage.visible(user).select(:id))
        .where(id: TextAnchor.where.not(id: TextAnchor.hidden_from(user).select(:id)).select(:task_link_id))
    end

    def self.open_count(user:, work_package:)
      accessible_to(user).where(work_package:, task_id: WorkPackage.with_status_open.select(:id)).count
    end

    # The work packages the user can still see, by the id of the to-do attached to them.
    def self.work_packages_by_task_id(user:, tasks:)
      ids = where(user:, task_id: tasks.map(&:id)).pluck(:task_id, :work_package_id).to_h
      work_packages = WorkPackage
                        .visible(user)
                        .where(id: ids.values)
                        .includes(:status, :project, :type)
                        .index_by(&:id)

      ids.transform_values { work_packages[it] }.compact
    end
  end
end
