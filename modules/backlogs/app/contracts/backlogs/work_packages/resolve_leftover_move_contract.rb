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

module Backlogs::WorkPackages
  # Leaves out the regular work package checks so that read-only work packages can be moved out
  # of a leftover sprint as well. Permissions are checked by Backlogs::Sprints::ResolveLeftoverService.
  class ResolveLeftoverMoveContract < ModelContract
    attribute :sprint
    attribute :position

    validate :sprint_assignable

    private

    def sprint_assignable
      return if model.sprint_id.nil?
      return if Sprint.assignable(project: model.project, user:).exists?(id: model.sprint_id)

      errors.add(:sprint, :not_assignable)
    end
  end
end
