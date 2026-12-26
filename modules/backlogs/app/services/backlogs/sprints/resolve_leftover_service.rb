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

class Backlogs::Sprints::ResolveLeftoverService < BaseServices::BaseContracted
  Destination = Data.define(:sprint, :at_bottom) do
    def target = sprint ? Backlogs::Target.for(sprint) : Backlogs::Target::InboxId
  end

  attr_reader :project

  def initialize(user:, sprint:, project:)
    super(user:, contract_options: { project: })
    self.model = sprint
    @project = project
  end

  protected

  # BatchMoveLocks locks this sprint together with the destination, ordered like batch moves do.
  # Locking this sprint up front, as the default context would, could deadlock with a batch move.
  def service_context(send_notifications:, &)
    in_user_context(send_notifications:, &)
  end

  def validate_params
    self.contract_options = contract_options.merge(destination:)

    super
  end

  def before_perform(service_call)
    @work_packages = destination ? locked_work_packages : []

    service_call
  end

  def persist(service_call)
    move_call = Backlogs::WorkPackages::MoveService
                  .new(user:)
                  .call(work_packages: @work_packages, sprint: destination.sprint, at_bottom: destination.at_bottom)

    service_call.add_dependent!(move_call)
    service_call.message = move_call.message if move_call.failure?
    service_call
  end

  def default_contract_class
    Backlogs::Sprints::ResolveLeftoverContract
  end

  private

  def destination
    return @destination if defined?(@destination)

    @destination = destination_for(params[:action].to_s, params[:move_to_sprint_id])
  end

  def destination_for(action, move_to_sprint_id)
    case action
    when "move_to_sprint"
      target_sprint = Sprint.find_by(id: move_to_sprint_id)
      Destination.new(sprint: target_sprint, at_bottom: false) if target_sprint
    when "move_to_top_of_backlog"
      Destination.new(sprint: nil, at_bottom: false)
    when "move_to_bottom_of_backlog"
      Destination.new(sprint: nil, at_bottom: true)
    end
  end

  def locked_work_packages
    locks.acquire_before_placement(prev_id: nil)

    work_packages = model.work_packages.where(project:).to_a
    locks.acquire_members(work_packages:, anchor: nil)

    still_in_leftover(work_packages)
  end

  def locks
    @locks ||= Backlogs::WorkPackages::BatchMoveLocks.new(project:,
                                                          source_targets: [Backlogs::Target.for(model)],
                                                          target: destination.target)
  end

  def still_in_leftover(work_packages)
    ids = WorkPackage.where(id: work_packages.map(&:id), project:, sprint: model).pluck(:id)
    work_packages.select { ids.include?(it.id) }
  end
end
