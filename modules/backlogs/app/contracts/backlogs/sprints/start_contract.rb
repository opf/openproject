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

module Backlogs::Sprints
  # Team managed sprints are started per project, so the acting project is
  # passed as +options[:project]+. Centrally managed sprints are started for
  # every project at once and are checked against their owning project.
  class StartContract < ::BaseContract
    validate :validate_permission
    validate :validate_received_by_project, if: -> { model.team_managed? }
    validate :validate_status_in_planning

    # The in_planning status is already validated. If it's not in_planning,
    # stop running the rest of validations in order to avoid stacking error messages.
    with_options if: -> { in_planning? } do
      validate :validate_dates_present
      validate :validate_finish_date_not_in_past
      validate :validate_only_one_active_sprint, unless: -> { model.allow_multiple_active_sprints? }
      validate :validate_not_receiving_shared_sprints
    end

    def self.can_start_or_complete?(user:, sprint:, project: sprint.project)
      user.allowed_in_project?(:start_complete_sprint, acting_project(sprint:, project:))
    end

    def self.can_start?(user:, sprint:, project:)
      can_start_or_complete?(user:, sprint:, project:) &&
        user.allowed_in_project?(:show_board_views, project)
    end

    def self.finish_date_in_past?(user:, sprint:)
      sprint.finish_date? && sprint.finish_date < user.time_zone.today
    end

    def self.acting_project(sprint:, project:)
      sprint.team_managed? ? project : sprint.project
    end

    private

    def project
      @project ||= self.class.acting_project(sprint: model, project: options[:project] || model.project)
    end

    def in_planning?
      model.status_for(project) == "in_planning"
    end

    def validate_permission
      return if self.class.can_start_or_complete?(user:, sprint: model, project:)

      errors.add :base, :error_unauthorized
    end

    # Leftover sprints, that the project no longer receives, cannot be started.
    def validate_received_by_project
      return if Sprint.native_to_sprint_source(project).exists?(id: model.id)

      errors.add :status, :not_received_by_project
    end

    def validate_status_in_planning
      return if in_planning?

      errors.add :status, :must_be_in_planning
    end

    def validate_dates_present
      return if model.start_date? && model.finish_date?

      errors.add :base, :dates_required
    end

    def validate_finish_date_not_in_past
      return unless self.class.finish_date_in_past?(user:, sprint: model)

      errors.add :status, :finish_date_in_past
    end

    def validate_only_one_active_sprint
      return if other_active_sprints.none?

      errors.add :status, :only_one_active_sprint_allowed
    end

    def other_active_sprints
      active_sprints.where.not(id: model.id)
    end

    def active_sprints
      if model.team_managed?
        Sprint.native_to_sprint_source(project).active_in(project)
      else
        Sprint.for_project(model.project).active
      end
    end

    # A project's own sprints shouldn't be started if the project is set to receive sprints.
    # Ignoring the multiple active sprints settings, because that is available only when
    # the project is not sharing sprints.
    def validate_not_receiving_shared_sprints
      return unless model.project.receive_shared_sprints?

      errors.add :status, :cannot_start_while_receiving_shared_sprints
    end
  end
end
