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
  # Where a to-do is among those of its owner: the bucket and the position in it. Closed to-dos keep theirs,
  # so that they return to it when they are reopened.
  class Placement < ApplicationRecord
    self.table_name = "planner_placements"

    BACKLOG = "backlog"
    NEXT = "next"
    BUCKETS = [BACKLOG, NEXT].freeze
    DEFERRED = "deferred"

    belongs_to :task, class_name: "WorkPackage"

    validates :bucket, inclusion: { in: [*BUCKETS, DEFERRED] }

    def self.of(task) = find_or_initialize_by(task_id: task.id)

    # To-dos wait for their reminder, wherever that was set.
    def self.defer_reminded(project, user:)
      reminders_in(project, user:).includes(remindable: :todo_placement).find_each do |reminder|
        date = reminder.remind_at.in_time_zone(user.time_zone).to_date
        placement = reminder.remindable.todo_placement
        of(reminder.remindable).defer_until(date) unless placement&.deferred? && placement.deferred_until == date
      end
    end

    def self.reminders_in(project, user:)
      Reminder
        .upcoming_and_visible_to(user)
        .where(remindable_type: "WorkPackage", remindable_id: WorkPackage.where(project:).select(:id))
    end
    private_class_method :reminders_in

    # Those that were deferred until today or earlier move on to what is next, the earliest on top.
    def self.release_deferred(project, user:)
      where(bucket: DEFERRED, deferred_until: ..user.today, task_id: WorkPackage.where(project:).select(:id))
        .where.not(task_id: reminders_in(project, user:).select(:remindable_id))
        .order(deferred_until: :desc, id: :desc)
        .each { it.move_to_top_of(NEXT) }
    end

    def deferred? = bucket == DEFERRED

    def defer_until(date)
      place(DEFERRED, deferred_until: date) { 0 }
    end

    def move_to_top_of(bucket)
      place(bucket) { (it.minimum(:position) || 1) - 1 }
    end

    def move_to_bottom_of(bucket)
      place(bucket) { (it.maximum(:position) || 0) + 1 }
    end

    def move_below(other)
      place(other.bucket) do |others|
        position = others.where(task_id: other.task_id).pick(:position) + 1
        others.where(position: position..).update_all("position = position + 1")
        position
      end
    end

    private

    def place(bucket, deferred_until: nil)
      transaction do
        Project.lock.find(task.project_id)

        others = self.class.where(bucket:, task_id: WorkPackage.where(project_id: task.project_id).select(:id))
                   .where.not(task_id:)
        update!(bucket:, deferred_until:, position: yield(others))
      end
    end
  end
end
