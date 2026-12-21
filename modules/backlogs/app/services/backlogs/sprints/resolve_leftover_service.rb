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

class Backlogs::Sprints::ResolveLeftoverService
  FAILURE_MESSAGES = {
    unauthorized: :notice_not_authorized,
    not_leftover: "backlogs.resolve_leftover_sprint_dialog_component.not_leftover",
    invalid_target: "backlogs.resolve_leftover_sprint_dialog_component.invalid_target"
  }.freeze

  Destination = Data.define(:sprint, :at_bottom) do
    def target = sprint ? Backlogs::Target.for(sprint) : Backlogs::Target::InboxId
  end

  attr_reader :user, :sprint, :project

  def initialize(user:, sprint:, project:)
    @user = user
    @sprint = sprint
    @project = project
  end

  def call(action:, move_to_sprint_id: nil)
    return failure(:unauthorized) unless user.allowed_in_project?(:manage_sprint_items, project)

    destination = destination_for(action.to_s, move_to_sprint_id)
    return failure(:invalid_target) unless destination

    move_work_packages(destination)
  end

  private

  def destination_for(action, move_to_sprint_id)
    case action
    when "move_to_sprint"
      target_sprint = Sprint.assignable(project:, user:).find_by(id: move_to_sprint_id)
      Destination.new(sprint: target_sprint, at_bottom: false) if target_sprint
    when "move_to_top_of_backlog"
      Destination.new(sprint: nil, at_bottom: false)
    when "move_to_bottom_of_backlog"
      Destination.new(sprint: nil, at_bottom: true)
    end
  end

  def move_work_packages(destination)
    result = nil

    WorkPackage.transaction do
      locks = locks_for(destination)
      locks.acquire_before_placement(prev_id: nil)

      result = if sprint.leftover_in?(project)
                 move_all(locked_work_packages(locks, destination), destination)
               else
                 failure(:not_leftover)
               end
      raise ActiveRecord::Rollback if result.failure?
    end

    result
  end

  # Inserting each work package at the top in descending order keeps the original order,
  # as does appending each one at the bottom in ascending order.
  def locked_work_packages(locks, destination)
    work_packages = sprint.work_packages.where(project:).reorder(position: destination.at_bottom ? :asc : :desc).to_a
    locks.acquire_members(work_packages:, anchor: nil)

    still_in_leftover = WorkPackage.where(id: work_packages.map(&:id), project:, sprint:).pluck(:id)
    work_packages.select { still_in_leftover.include?(it.id) }
  end

  def locks_for(destination)
    Backlogs::WorkPackages::BatchMoveLocks.new(project:,
                                               source_targets: [Backlogs::Target.for(sprint)],
                                               target: destination.target)
  end

  def move_all(work_packages, destination)
    result = ServiceResult.success(result: sprint)

    work_packages.each do |work_package|
      # Each move shifts the positions of the remaining work packages, leaving loaded records stale.
      work_package.reload
      result.add_dependent!(move(work_package, destination))
    end

    result.message = result.dependent_results.find(&:failure?)&.message if result.failure?
    result
  end

  def move(work_package, destination)
    attributes = { sprint: destination.sprint }
    attributes[:position] = 1 unless destination.at_bottom

    ::WorkPackages::UpdateService
      .new(user:, model: work_package, contract_class: Backlogs::WorkPackages::ResolveLeftoverMoveContract)
      .call(**attributes, journal_skip_aggregation: true, send_notifications: false)
  end

  def failure(reason)
    ServiceResult.failure(message: I18n.t(FAILURE_MESSAGES.fetch(reason)))
  end
end
