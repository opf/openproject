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

module Sprints::Scopes::Leftover
  extend ActiveSupport::Concern

  class_methods do
    # Sprints that only remain visible in the project because some of its work packages
    # are still assigned to them, after a change in sprint sharing (settings, moving or
    # copying projects) means the project no longer receives them from its sprint source.
    # Leftovers are kept so no assignment is lost and vanish once their last work package
    # of the project is removed. Completed sprints are never leftovers, so the reports of
    # past sprints keep working.
    def leftover_for(project)
      from_work_packages = WorkPackage.where(project:).where.not(sprint_id: nil)

      where(id: from_work_packages.select(:sprint_id))
        .where.not(project_id: project.sprint_source.select(:id))
        .where.not(status: :completed)
    end
  end
end
