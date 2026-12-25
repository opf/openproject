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
  # Attaches a to-do to the one work package it is about. Unlike a Relation, which others see at least as
  # an undisclosed entry on the work package, it is only ever shown to the user it belongs to and those the
  # user shares the to-do with. Administrators are no exception.
  class TaskLink < ApplicationRecord
    self.table_name = "planner_task_links"

    belongs_to :user
    belongs_to :task, class_name: "WorkPackage"
    belongs_to :work_package
    has_one :text_anchor, inverse_of: :task_link, dependent: :delete

    validates :task_id, uniqueness: true

    def self.accessible_to(user)
      shared = Member.where(principal: user, entity_type: WorkPackage.name).select(:entity_id)

      where(user:)
        .or(where(task_id: shared))
        .where(task_id: WorkPackage.visible(user).where(project_id: Project.personal_workspaces.select(:id)).select(:id))
    end

    # To-dos the user moved out of "My space" are no longer private, so they are left out.
    def self.private_tasks(user:, work_package:)
      WorkPackage
        .visible(user)
        .where(id: where(user:, work_package:).select(:task_id), project_id: user.pref.planner_project_id)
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
