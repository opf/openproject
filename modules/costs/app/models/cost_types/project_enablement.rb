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

module CostTypes
  class ProjectEnablement < ::ProjectEnablement::Definition
    delegate :name, to: :subject

    def enabled_projects
      ::Project.where(id: CostTypesProject.where(cost_type: subject).select(:project_id))
    end

    def enable(projects, include_sub_items:)
      CostTypeProjects::BulkCreateService
        .new(user:, projects:, model: subject, include_sub_projects: include_sub_items)
        .call
    end

    def disable(projects)
      results = CostTypesProject.where(cost_type: subject, project: projects).map do |mapping|
        CostTypeProjects::DeleteService.new(user:, model: mapping).call
      end
      failures = results.reject(&:success?)

      failures.empty? ? ServiceResult.success : ServiceResult.failure(errors: failures.map(&:errors))
    end

    def route_params = { controller: "/admin/cost_types/cost_type_projects", cost_type_id: subject.id }

    def i18n_scope = "cost_types.admin.cost_type_projects"

    def toggle_all? = true

    def enabled_for_all? = subject.for_all_projects?

    def enabled_everywhere_implicitly? = subject.for_all_projects?

    def toggle_all(enable)
      subject.for_all_projects = enable
      ServiceResult.new(success: subject.save, result: subject, errors: subject.errors)
    end
  end
end
