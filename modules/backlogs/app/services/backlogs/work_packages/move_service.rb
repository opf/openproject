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

# Moves work packages to the top or the bottom of a sprint or the backlog inbox, keeping
# their order. Callers lock and validate the destination once for the whole move.
class Backlogs::WorkPackages::MoveService
  attr_reader :user

  def initialize(user:)
    @user = user
  end

  def call(work_packages:, sprint:, at_bottom:)
    result = ServiceResult.success(result: work_packages)

    in_move_order(work_packages, at_bottom).each do |work_package|
      # Each move shifts the positions of the remaining work packages, leaving loaded records stale.
      work_package.reload
      result.add_dependent!(move(work_package, sprint, at_bottom))
    end

    result.message = result.dependent_results.find(&:failure?)&.message if result.failure?
    result
  end

  private

  # Inserting each work package at the top in descending order keeps the original order,
  # as does appending each one at the bottom in ascending order.
  def in_move_order(work_packages, at_bottom)
    by_position = work_packages.sort_by { [it.position.nil? ? 1 : 0, it.position.to_i, it.id] }
    at_bottom ? by_position : by_position.reverse
  end

  # The sprint reports read which work packages were in a sprint from the journals valid at its
  # start and completion. Merged into an earlier journal, a move would rewrite that history.
  def move(work_package, sprint, at_bottom)
    attributes = { sprint: }
    attributes[:position] = 1 unless at_bottom

    ::WorkPackages::UpdateService
      .new(user:, model: work_package, contract_class: Backlogs::WorkPackages::MoveToBacklogContract)
      .call(**attributes, journal_skip_aggregation: true, send_notifications: false)
      .on_success { |call| call.result.move_to_bottom if at_bottom }
  end
end
