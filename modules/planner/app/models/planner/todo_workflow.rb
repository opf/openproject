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
  # To-dos are either open or done. The statuses are the instance's own, as those can be renamed or
  # replaced, but which of them a to-do can have does not depend on any configured workflow.
  class TodoWorkflow
    def self.applies_to?(work_package)
      work_package.type_id.present? && work_package.type_id == BuiltIn.type_id
    end

    def self.statuses
      Status.where(id: [open_status, done_status].compact)
    end

    def self.open_status
      open = Status.order_by_position.reject(&:closed?)
      open.find(&:is_default?) || open.first
    end

    def self.done_status
      Status.order_by_position.find(&:closed?)
    end
  end
end
