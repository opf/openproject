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

module Statuses
  class DeleteContract < ::DeleteContract
    delete_permission :admin

    validate :not_the_default_status
    validate :not_the_default_of_workflows
    validate :not_used_by_work_packages
    validate :no_work_packages_in_archived_projects

    private

    def not_the_default_status
      errors.add(:base, :is_default) if model.is_default?
    end

    def not_the_default_of_workflows
      count = model.defaulting_workflows.count
      errors.add(:base, :default_of_workflows, count:) if count.positive?
    end

    def not_used_by_work_packages
      count = work_packages.count
      errors.add(:base, :in_use_by_work_packages, count:) if count.positive?
    end

    # Work packages of archived projects are missing from the work package list.
    def no_work_packages_in_archived_projects
      project_ids = Project.archived.where(id: work_packages.select(:project_id)).pluck(:id)
      errors.add(:base, :in_archived_projects, count: project_ids.size, project_ids:) if project_ids.any?
    end

    def work_packages = WorkPackage.where(status: model)
  end
end
