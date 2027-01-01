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

class Backlogs::Sprints::StartService < BaseServices::BaseContracted
  # +project+ is the project starting the sprint. It only matters for team managed
  # sprints, which every project starts on its own.
  def initialize(user:, model:, project: model.project, contract_class: ::Backlogs::Sprints::StartContract)
    super(user:, contract_class:, contract_options: { project: })
    self.model = model
    @project = ::Backlogs::Sprints::StartContract.acting_project(sprint: model, project:)
  end

  private

  attr_reader :project

  def service_context(send_notifications:, &)
    # Lock on the project rather than the sprint, so that concurrent attempts to start
    # different sprints within the same project are serialized. A database constraint
    # can't be used here, because the uniqueness check is conditioned on the project's
    # allow_multiple_active_sprints setting.
    in_context(project, send_notifications:, &)
  end

  def persist(service_call)
    ensure_task_boards(service_call)
    return service_call if service_call.failure?

    started = model.team_managed? ? SprintExecution.new(sprint: model, project:) : model
    unless started.update(started_at: Time.zone.now)
      service_call.success = false
      service_call.errors = started.errors
    end

    service_call
  end

  def ensure_task_boards(service_call)
    projects = model.team_managed? ? [project] : Sprint.receiving_projects(model)

    projects.each do |board_project|
      next if model.task_board_for(board_project).present?

      service_call.add_dependent!(
        Boards::SprintTaskBoardCreateService
          .new(user: User.system)
          .call(project: board_project, sprint: model, name: board_name)
      )
    end
  end

  def board_name
    "#{model.project.name}: #{model.name}"
  end
end
