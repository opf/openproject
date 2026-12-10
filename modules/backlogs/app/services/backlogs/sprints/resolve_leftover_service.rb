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
  BACKLOG_ACTIONS = %w[move_to_top_of_backlog move_to_bottom_of_backlog].freeze

  attr_reader :user, :sprint, :project

  def initialize(user:, sprint:, project:)
    @user = user
    @sprint = sprint
    @project = project
  end

  def call(action:, move_to_sprint_id: nil)
    return unauthorized unless user.allowed_in_project?(:manage_sprint_items, project)
    return not_leftover unless sprint.leftover_in?(project)

    target_result = resolve_target_sprint(action.to_s, move_to_sprint_id)
    return target_result if target_result.failure?

    move_work_packages(action.to_s, target_result.result)
  end

  private

  def resolve_target_sprint(action, move_to_sprint_id)
    if action == "move_to_sprint"
      target_sprint = Sprint.assignable(project:, user:).find_by(id: move_to_sprint_id)
      target_sprint ? ServiceResult.success(result: target_sprint) : invalid_target
    elsif BACKLOG_ACTIONS.include?(action)
      ServiceResult.success(result: nil)
    else
      invalid_target
    end
  end

  def move_work_packages(action, target_sprint)
    result = ServiceResult.success(result: sprint)

    WorkPackage.transaction do
      work_packages_in_move_order(action).each do |work_package|
        # Each move shifts the positions of the remaining work packages, leaving loaded records stale.
        work_package.reload
        result.add_dependent!(move(work_package, target_sprint, action))
      end

      raise ActiveRecord::Rollback if result.failure?
    end

    result.message = result.dependent_results.find(&:failure?)&.message if result.failure?
    result
  end

  # Inserting each work package at the top in descending order keeps the original order,
  # as does appending each one at the bottom in ascending order.
  def work_packages_in_move_order(action)
    direction = action == "move_to_bottom_of_backlog" ? :asc : :desc

    sprint.work_packages.where(project:).reorder(position: direction).to_a
  end

  def move(work_package, target_sprint, action)
    attributes = { sprint: target_sprint }
    attributes[:position] = 1 unless action == "move_to_bottom_of_backlog"

    ::WorkPackages::UpdateService
      .new(user:, model: work_package, contract_class: Backlogs::WorkPackages::ResolveLeftoverMoveContract)
      .call(**attributes, journal_skip_aggregation: true)
  end

  def invalid_target
    ServiceResult.failure(message: I18n.t("backlogs.resolve_leftover_sprint_dialog_component.invalid_target"))
  end

  def unauthorized
    ServiceResult.failure(message: I18n.t(:notice_not_authorized))
  end

  def not_leftover
    ServiceResult.failure(message: I18n.t("backlogs.resolve_leftover_sprint_dialog_component.not_leftover"))
  end
end
