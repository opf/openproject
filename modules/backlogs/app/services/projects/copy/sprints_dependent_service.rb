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

module Projects::Copy
  class SprintsDependentService < Dependency
    def self.human_name
      I18n.t("projects.copy.sprints")
    end

    def source_count
      source.sprints.count
    end

    protected

    def copy_dependency(*)
      state.sprint_id_lookup = copy_owned_sprints.merge(preserved_shared_sprints)
      copy_executions(state.sprint_id_lookup.except(*@sprint_ids_taken_over_centrally))
    end

    def copy_executions(sprint_id_lookup)
      rows = SprintExecution.where(project: source, sprint_id: sprint_id_lookup.keys).map do |execution|
        { sprint_id: sprint_id_lookup[execution.sprint_id],
          project_id: target.id,
          started_at: execution.started_at,
          completed_at: execution.completed_at }
      end

      SprintExecution.insert_all!(rows) if rows.any?
    end

    # Sprints owned by the source project are recreated on the copy; the lookup
    # maps each source id to its copy so the copied work packages follow. Only
    # the source's own goal is carried over (a shared sprint may hold goals
    # owned by other projects); a sprint without one is handled by the model's
    # +reject_if+ on blank text. A copy that no longer manages its sprints per
    # team falls back to their central state, so the source's execution becomes
    # that central state instead of being copied as an execution. Goals,
    # executions and the owner are eager-loaded so the per project lookups do
    # not query per sprint.
    def copy_owned_sprints
      @sprint_ids_taken_over_centrally = []
      source_scope = source.sprints.includes(:goals, :executions, :project)

      copy_collection_with_id_map(:sprints, source_scope:) do |source_sprint|
        goal_attributes(source_sprint).merge(central_state_attributes(source_sprint))
      end
    end

    def goal_attributes(source_sprint)
      { goals_attributes: [{ text: source_sprint.goal_text_for(source), project_id: target.id }] }
    end

    def central_state_attributes(source_sprint)
      if source_sprint.team_managed? && !target_manages_sprints_per_team?
        @sprint_ids_taken_over_centrally << source_sprint.id
        { started_at: source_sprint.started_at_for(source),
          completed_at: source_sprint.completed_at_for(source) }
      else
        {}
      end
    end

    def target_manages_sprints_per_team?
      target.shares_own_sprints? && target.team_managed_sprints?
    end

    # Sprints owned by another project that the source's work packages
    # reference — through sharing, or because a work package moved into the
    # source while keeping its sprint. That association is valid state, so the
    # copy keeps it: each foreign sprint id maps to itself, while owned sprints
    # remap to their copies above.
    def preserved_shared_sprints
      Sprint.where(id: source.work_packages.select(:sprint_id))
            .where.not(project_id: source.id)
            .pluck(:id)
            .index_with { |id| id }
    end

    # The origin identifies the imported sprint eg. from Jira, so only the source may keep it.
    def copyable_attributes(source_record)
      super.except(*Sprints::Origin::ATTRIBUTES)
    end
  end
end
