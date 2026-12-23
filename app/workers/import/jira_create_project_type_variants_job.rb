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
  class JiraCreateProjectTypeVariantsJob < ApplicationJob
    include Import::JiraJobLogging

    self.jira_object_type = "issueType"

    def text
      jira_project_name = Import::JiraProject.find(arguments[1]).payload["name"]
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title", jira_project_name:)
    end

    def perform(jira_import_id, jira_project_id)
      @jira_import = Import::JiraImport.find(jira_import_id)
      jira_project = Import::JiraProject.find(jira_project_id)
      @project = @jira_import.find_op_leg!(jira_project)
      @type_statuses = Import::JiraTypeStatuses.new(@jira_import, jira_project:)
      @variants_service = Import::JiraTypeVariants::ApplyService.new(user: User.system, jira_import: @jira_import)

      used_types(jira_project_id).each do |type|
        with_log_context(jira_object_id_or_name: type.name) { create_type_variant(type) }
      end
    end

    private

    def used_types(jira_project_id)
      type_names = Import::JiraIssue
                     .where(jira_import_id: @jira_import.id, jira_project_id:)
                     .distinct
                     .pluck(Arel.sql("payload #>> '{fields,issuetype,name}'"))

      type_names.map { @jira_import.find_op_leg_by_name!(Type, it) }.uniq
    end

    def create_type_variant(type)
      service_call = @variants_service.call(type:, project: @project)
      raise service_call.message if service_call.failure?

      set_up_workflow(type, service_call.result.workflow_id)
    end

    def set_up_workflow(type, workflow_id)
      workflow = Workflow.find(workflow_id)
      set_default_status(workflow, @type_statuses.default_for_type(type.name))
      allow_transitions(workflow_id, @type_statuses.for_type(type.name) | [workflow.default_status])
    end

    # Without a status that can be the default, the workflow keeps the one copied from the type.
    def set_default_status(workflow, default_status)
      return unless default_status

      service_call = Workflows::UpdateService
                       .new(user: User.system, model: workflow)
                       .call(default_status_id: default_status.id)

      raise service_call.message if service_call.failure?
    end

    # Loads its own role and workflow because BulkUpdateService leaves every transition it builds on the ones it's given.
    # For more context, see https://community.openproject.org/wp/JIM-366.
    def allow_transitions(workflow_id, statuses)
      role = Role.find_by!(name: "JiraMember")
      workflow = Workflow.find(workflow_id)

      service_call = Workflows::BulkUpdateService
                       .new(role:, workflow:, tab: "always")
                       .call(transitions_between(statuses))

      raise service_call.message if service_call.failure?
    end

    def transitions_between(statuses)
      to_every_status = statuses.map(&:id).index_with { ["always"] }

      to_every_status.transform_values { to_every_status }
    end
  end
end
