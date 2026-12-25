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

class LimitPlannerTaskLinksToOneWorkPackage < ActiveRecord::Migration[8.1]
  class TaskLink < ApplicationRecord
    self.table_name = "planner_task_links"
  end

  class WorkPackage < ApplicationRecord
    self.table_name = "work_packages"
    self.inheritance_column = nil
  end

  def up
    delete_all_but_the_first_link
    move_references_out_of_subjects

    remove_index :planner_task_links, %i[task_id work_package_id]
    add_index :planner_task_links, :task_id, unique: true
  end

  def down
    remove_index :planner_task_links, :task_id
    add_index :planner_task_links, %i[task_id work_package_id], unique: true
  end

  private

  def delete_all_but_the_first_link
    TaskLink.where.not(id: TaskLink.group(:task_id).select("MIN(id)")).delete_all
  end

  def move_references_out_of_subjects
    TaskLink.find_each do |link|
      task = WorkPackage.find(link.task_id)
      work_package = WorkPackage.find(link.work_package_id)
      subject = without_reference(task.subject, [work_package.id, work_package.identifier].compact)

      task.update_columns(subject: subject.presence || work_package.subject)
    end
  end

  def without_reference(subject, ids)
    reference = /(?<![\w#])\#{1,3}(?:#{ids.map { Regexp.escape(it.to_s) }.join('|')})\b/

    subject.sub(/\A\s*#{reference}\s*|\s*#{reference}\s*\z/, "")
  end
end
