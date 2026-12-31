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
  def initialize(user:, model:)
    super(user:)
    self.model = model
  end

  protected

  # Settled here, ahead of #before_perform moving the unfinished work out, rather than when the
  # sprint row is written. The burndown reads the sprint up to completed_at, and the moves take
  # that work out of the sprint as they are journalled, so a stamp taken afterward leaves every
  # finished sprint reporting nothing remaining however much of it there was.
  def validate_params
    self.params = params.reverse_merge(completed_at: Time.zone.now)
    self.contract_options = contract_options.merge(move_to_sprint: target_sprint) if moving_to_sprint?

    super
  end

  def before_perform(service_call)
    return service_call unless move_destination

    move_call = Backlogs::WorkPackages::MoveService
                  .new(user:)
                  .call(work_packages: open_work_packages.to_a, **move_destination)
    service_call.add_dependent!(move_call)
    service_call
  end

  def persist(service_call)
    model.update!(completed_at: params[:completed_at])
    service_call
  end

  def default_contract_class
    ::Backlogs::Sprints::FinishContract
  end

  private

  def open_work_packages
    model.work_packages.without_status_considered_closed
  end

  def move_destination
    case params[:unfinished_action]
    when "move_to_sprint"
      { sprint: target_sprint, at_bottom: false } if target_sprint
    when "move_to_top_of_backlog"
      { sprint: nil, at_bottom: false }
    when "move_to_bottom_of_backlog"
      { sprint: nil, at_bottom: true }
    end
  end

  def moving_to_sprint?
    params[:unfinished_action] == "move_to_sprint"
  end

  def target_sprint
    return @target_sprint if defined?(@target_sprint)

    @target_sprint = Sprint.find_by(id: params[:move_to_sprint_id])
  end
end
