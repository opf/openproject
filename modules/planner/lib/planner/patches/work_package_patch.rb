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

module Planner::Patches::WorkPackagePatch
  extend ActiveSupport::Concern

  included do
    has_one :todo_placement, class_name: "Planner::Placement", foreign_key: :task_id, inverse_of: :task
    has_many :planner_discussions, class_name: "Planner::Discussion", dependent: :destroy

    after_save :add_to_backlog, if: -> { saved_change_to_project_id? && project.personal_workspace? }

    singleton_class.prepend HiddenFromAdministrators
  end

  def add_to_backlog = Planner::PlaceTaskService.new(work_package: self).call(to: Planner::Placement::BACKLOG)

  module HiddenFromAdministrators
    def allowed_to(user, permission)
      return super unless Planner::AdminAccess.restricted?(user)

      super.where.not(project_id: Project.personal_workspaces_closed_to(user))
    end
  end
end
