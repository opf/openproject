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
  # Team managed sprints are completed per project, so the acting project is
  # passed as +options[:project]+, as for the StartContract.
  class FinishContract < ModelContract
    validate :sprint_must_be_active
    validate :user_allowed_to_finish
    validate :no_unfinished_work_packages

    def self.model
      Sprint
    end

    private

    def project
      @project ||= StartContract.acting_project(sprint: model, project: options[:project] || model.project)
    end

    def sprint_must_be_active
      errors.add(:status, :not_active) unless model.status_for(project) == "active"
    end

    def user_allowed_to_finish
      return if StartContract.can_start_or_complete?(user:, sprint: model, project:)

      errors.add(:base, :error_unauthorized)
    end

    def no_unfinished_work_packages
      unfinished_work_package_count = work_packages.without_status_considered_closed.count

      errors.add(:base, :unfinished_work_packages, count: unfinished_work_package_count) if unfinished_work_package_count > 0
    end

    def work_packages
      model.team_managed? ? model.work_packages.where(project:) : model.work_packages
    end
  end
end
