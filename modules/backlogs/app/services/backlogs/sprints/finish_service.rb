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

class Backlogs::Sprints::FinishService < BaseServices::BaseContracted
  # +project+ is the project completing the sprint. It only matters for team managed
  # sprints, which every project completes on its own.
  def initialize(user:, model:, project: model.project)
    super(user:, contract_options: { project: })
    self.model = model
    @project = ::Backlogs::Sprints::StartContract.acting_project(sprint: model, project:)
  end

  protected

  # Settled here, ahead of #before_perform moving the unfinished work out, rather than when the
  # sprint row is written. The burndown reads the sprint up to completed_at, and the moves take
  # that work out of the sprint as they are journalled, so a stamp taken afterward leaves every
  # finished sprint reporting nothing remaining however much of it there was.
  def validate_params
    self.params = params.reverse_merge(completed_at: Time.zone.now)

    super
  end

  def before_perform(service_call)
    case params[:unfinished_action]
    when "move_to_sprint"
      @target_sprint = Sprint.find_by(id: params[:move_to_sprint_id])
      move_to_sprint(@target_sprint).each { |result| service_call.add_dependent!(result) }
    when "move_to_top_of_backlog"
      move_to_backlog(position: 1).each { |result| service_call.add_dependent!(result) }
    when "move_to_bottom_of_backlog"
      move_to_backlog(position: nil).each { |result| service_call.add_dependent!(result) }
    end

    service_call
  end

  def persist(service_call)
    completed = model.team_managed? ? model.execution_for(project) : model
    completed.update!(completed_at: params[:completed_at])
    service_call
  end

  def default_contract_class
    ::Backlogs::Sprints::FinishContract
  end

  private

  attr_reader :project

  def open_work_packages
    work_packages = model.team_managed? ? model.work_packages.where(project:) : model.work_packages
    work_packages.without_status_considered_closed
  end

  def move_to_sprint(target_sprint)
    open_work_packages.order(position: :desc).map do |wp|
      move(wp, contract_class: ::Backlogs::WorkPackages::MoveBetweenSprintsContract, sprint: target_sprint, position: 1)
    end
  end

  def move_to_backlog(position:)
    # Process descending for top (each inserted at 1 preserves original order at top),
    # ascending for bottom (each appended to end preserves original order at bottom).
    order_direction = position ? :desc : :asc
    call_args = { sprint: nil }
    call_args[:position] = position if position

    open_work_packages.order(position: order_direction).map do |wp|
      # Moving the previous work package out of the sprint shifted this one's
      # position via update_all, leaving the loaded record stale.
      wp.reload
      move(wp, contract_class: ::Backlogs::WorkPackages::MoveToBacklogContract, **call_args)
    end
  end

  # The sprint reports read which work packages were in the sprint from the journals valid at its
  # start and completion. Merged into a journal written before then, a move would rewrite that
  # history and the work package would vanish from the sprint altogether.
  def move(work_package, contract_class:, **)
    ::WorkPackages::UpdateService
      .new(user:, model: work_package, contract_class:)
      .call(**, journal_skip_aggregation: true)
  end
end
