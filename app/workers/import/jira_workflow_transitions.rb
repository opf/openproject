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
  module JiraWorkflowTransitions
    module_function

    def allow_all_status_transitions(role, workflow)
      Rails.logger.tagged("jira_object_type:workflow", "jira_object_id_or_name:#{workflow.name}") do
        # Pass copies of the role and workflow to avoid reusing the objects the import keeps for a whole project
        # (@project_role and the type's workflow), because BulkUpdateService attaches every transition it builds to them
        # in memory. The import also adds members with that role, twice per work package, and saving a member makes
        # Rails validate the role together with all those unsaved transitions, so the cost of every member would grow
        # with each workflow update.
        call = Workflows::BulkUpdateService
                 .new(role: Role.find(role.id), workflow: Workflow.find(workflow.id), tab: "always")
                 .call(all_status_transitions)
        if call.failure?
          Rails.logger.error call.message
          raise call.message
        end
      end
    end

    def all_status_transitions
      status_ids = Status.pluck(:id)
      to_every_status = status_ids.index_with { ["always"] }
      status_ids.index_with { to_every_status }
    end
  end
end
