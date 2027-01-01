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

module Sprints::Scopes::StatusInProject
  extend ActiveSupport::Concern

  class_methods do
    def in_planning_in(project)
      status_in(central: where(started_at: nil),
                team: where(execution_of(project).arel.exists.not))
    end

    def active_in(project)
      status_in(central: where.not(started_at: nil).where(completed_at: nil),
                team: where(execution_of(project).where(executions: { completed_at: nil }).arel.exists))
    end

    def completed_in(project)
      status_in(central: where.not(completed_at: nil),
                team: where(execution_of(project).where.not(executions: { completed_at: nil }).arel.exists))
    end

    def not_completed_in(project)
      status_in(central: where(completed_at: nil),
                team: where(execution_of(project).where.not(executions: { completed_at: nil }).arel.exists.not))
    end

    private

    def started_and_completed_at_in(project)
      central = [arel_table[:started_at], arel_table[:completed_at]]
      return central unless OpenProject::FeatureDecisions.team_managed_sprints_active?

      central.map { |column| column_in(project, column) }
    end

    def column_in(project, column)
      own_execution = execution_of(project).reselect(SprintExecution.arel_table.alias("executions")[column.name])

      Arel::Nodes::Case.new
        .when(team_managed_owner.arel.exists).then(Arel::Nodes::Grouping.new(own_execution.arel))
        .else(column)
    end

    def status_in(central:, team:)
      return central unless OpenProject::FeatureDecisions.team_managed_sprints_active?

      owner_manages_per_team = team_managed_owner.arel.exists
      team.where(owner_manages_per_team).or(central.where(owner_manages_per_team.not))
    end

    def execution_of(project)
      SprintExecution
        .from("sprint_executions executions")
        .where("executions.sprint_id = sprints.id")
        .where(executions: { project_id: project.id })
        .select(1)
    end

    def team_managed_owner
      Project
        .from("projects owners")
        .where("owners.id = sprints.project_id")
        .where("owners.settings->>'sprint_sharing' IN (?)",
               [Projects::SprintSettings::SHARE_ALL_PROJECTS, Projects::SprintSettings::SHARE_SUBPROJECTS])
        .where("owners.settings->>'sprint_management' = ?", Projects::SprintSettings::TEAM_MANAGED)
        .select(1)
    end
  end
end
