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

module Import
  module JiraProjectSettings
    module_function

    def enable_backlogs(project)
      return if project.module_enabled?(:backlogs)

      project.enabled_modules.create!(name: "backlogs") unless project.module_enabled?(:backlogs)
      Rails.logger.info "Enabled backlogs for project #{project.identifier}"
    end

    def enable_backlogs_for_story_points(project)
      return unless WorkPackage.where(project:).where.not(story_points: nil).any?

      enable_backlogs(project)
    end

    def allow_multiple_active_sprints(project)
      return if project.allow_multiple_active_sprints?

      project.update!(allow_multiple_active_sprints: true)
      Rails.logger.warn "Project #{project.identifier} has several active sprints, multiple active sprints are allowed"
    end

    def allow_multiple_active_sprints_if_several_active(project)
      return unless Sprint.for_project(project).active.many?

      allow_multiple_active_sprints(project)
    end
  end
end
