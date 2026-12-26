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

module Projects::SprintSettings
  extend ActiveSupport::Concern

  NO_SHARING         = "no_sharing"
  SHARE_ALL_PROJECTS = "share_all_projects"
  SHARE_SUBPROJECTS  = "share_subprojects"
  RECEIVE_SHARED     = "receive_shared"

  SPRINT_SHARING_MODES = [NO_SHARING, SHARE_ALL_PROJECTS, SHARE_SUBPROJECTS, RECEIVE_SHARED].freeze

  CENTRALLY_MANAGED = "centrally_managed"
  TEAM_MANAGED      = "team_managed"

  SPRINT_MANAGEMENT_MODES = [CENTRALLY_MANAGED, TEAM_MANAGED].freeze

  BACKLOGS_UNIT_STORY_POINTS = "story_points"
  BACKLOGS_UNIT_TIME = "time"
  BACKLOGS_UNIT_NONE = "none"

  ESTIMATION_UNITS = [BACKLOGS_UNIT_STORY_POINTS, BACKLOGS_UNIT_TIME, BACKLOGS_UNIT_NONE].freeze

  included do
    store_attribute :settings, :sprint_sharing, :string
    store_attribute :settings, :sprint_management, :string
    store_attribute :settings, :allow_multiple_active_sprints, :boolean
    store_attribute :settings, :estimation_unit, :string

    scopes :share_sprints_with_all_projects,
           :share_sprints_with_subprojects,
           :receive_shared_sprints,
           :not_sharing_sprints
  end

  class_methods do
    def global_sprint_sharer
      global_sprint_sharer_relation.first
    end

    def global_sprint_sharer_relation
      share_sprints_with_all_projects.active.limit(1)
    end

    # Returns the projects that are sharers for the provided projects
    # Covers three cases:
    #
    # 1. Non-receiving allowed projects (sprint_source = self)
    # 2. The closest share_subprojects ancestor of each receiving allowed project
    # 3. The global sharer for receiving projects that have no share_subprojects ancestor
    def sprint_source_for(projects) # rubocop:disable Metrics/AbcSize
      share_subprojects = Projects::SprintSettings::SHARE_SUBPROJECTS

      receiving_in_allowed = projects.receive_shared_sprints
      receiving_ids_sql = receiving_in_allowed.select(:id).to_sql

      # Case 1: Non-receiving allowed projects (sprint_source = self)
      direct = projects
                 .where("settings->>'sprint_sharing' IS DISTINCT FROM ?",
                        Projects::SprintSettings::RECEIVE_SHARED)
                 .select(:id)

      # Case 2: Closest share_subprojects ancestor for each receiving project.
      # Project S is a source if there EXISTS a receiving project R in projects
      # such that S is an ancestor of R and no closer share_subprojects ancestor exists.
      closest_ancestors = Project.share_sprints_with_subprojects.where(<<~SQL.squish).select(:id)
        EXISTS (
          SELECT 1 FROM projects receiving
          WHERE receiving.id IN (#{receiving_ids_sql})
            AND projects.lft < receiving.lft
            AND projects.rgt > receiving.rgt
            AND NOT EXISTS (
              SELECT 1 FROM projects closer
              WHERE closer.settings->>'sprint_sharing' = '#{share_subprojects}'
                AND closer.lft < receiving.lft
                AND closer.rgt > receiving.rgt
                AND closer.lft > projects.lft
            )
        )
      SQL

      # Case 3: Global sharer for receiving projects that have no share_subprojects ancestor.
      # The global sharer is wrapped in WHERE IN to avoid a LIMIT clause inside a UNION member.
      global_sharer = Project
                        .where(id: Project.global_sprint_sharer_relation)
                        .where(<<~SQL.squish).select(:id)
                          EXISTS (
                            SELECT 1 FROM projects receiving
                            WHERE receiving.id IN (#{receiving_ids_sql})
                              AND NOT EXISTS (
                                SELECT 1 FROM projects anc
                                WHERE anc.settings->>'sprint_sharing' = '#{share_subprojects}'
                                  AND anc.lft < receiving.lft
                                  AND anc.rgt > receiving.rgt
                              )
                          )
                        SQL

      sharing_union = Arel::Nodes::Union.new(
        direct.arel,
        Arel::Nodes::Union.new(closest_ancestors.arel, global_sharer.arel)
      )

      Project.where(arel_table[:id].in(sharing_union))
    end
  end

  # `default:` cannot be reliably used on the store_attribute declaration,
  # see config/initializers/store_attribute.rb for more details.
  def sprint_sharing
    super || NO_SHARING
  end

  def sprint_management
    if OpenProject::FeatureDecisions.team_managed_sprints_active?
      super || CENTRALLY_MANAGED
    else
      CENTRALLY_MANAGED
    end
  end

  def centrally_managed_sprints?
    sprint_management == CENTRALLY_MANAGED
  end

  def team_managed_sprints?
    sprint_management == TEAM_MANAGED
  end

  def allow_multiple_active_sprints
    super || false
  end

  def estimation_unit
    if OpenProject::FeatureDecisions.project_settings_estimation_unit_active?
      super || BACKLOGS_UNIT_STORY_POINTS
    else
      BACKLOGS_UNIT_STORY_POINTS
    end
  end

  def estimation_unit_none?
    estimation_unit == BACKLOGS_UNIT_NONE
  end

  def estimation_unit_story_points?
    estimation_unit == BACKLOGS_UNIT_STORY_POINTS
  end

  def estimation_unit_time?
    estimation_unit == BACKLOGS_UNIT_TIME
  end

  def share_sprints_with_all_projects?
    sprint_sharing == SHARE_ALL_PROJECTS
  end

  def share_sprints_with_subprojects?
    sprint_sharing == SHARE_SUBPROJECTS
  end

  def shares_own_sprints?
    share_sprints_with_all_projects? || share_sprints_with_subprojects?
  end

  def receive_shared_sprints?
    sprint_sharing == RECEIVE_SHARED
  end

  def sprint_sharing_was_receiving?
    sprint_sharing_was == RECEIVE_SHARED
  end

  def not_sharing_sprints?
    sprint_sharing == NO_SHARING
  end

  def not_sharing_sprints!
    return if not_sharing_sprints?

    update_column(:settings, settings.merge("sprint_sharing" => NO_SHARING))
  end

  def sprint_source
    self.class.sprint_source_for(Project.where(id:))
  end
end
