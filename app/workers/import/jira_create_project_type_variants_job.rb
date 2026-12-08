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
      @project = @jira_import.references.find_op_leg!(jira_project)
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

      type_names.map { @jira_import.references.find_op_leg_by_name!(Type, it) }.uniq
    end

    def create_type_variant(type)
      service_call = @variants_service.call(type:, project: @project)
      raise service_call.message if service_call.failure?

      allow_all_status_transitions(service_call.result)
    end

    # Loads its own role and workflow because BulkUpdateService leaves every transition it builds on the ones it's given.
    # For more context, see https://community.openproject.org/wp/JIM-366.
    def allow_all_status_transitions(variant)
      role = Role.find_by!(name: "JiraMember")
      workflow = Workflow.find(variant.workflow_id)

      service_call = Workflows::BulkUpdateService
                       .new(role:, workflow:, tab: "always")
                       .call(all_status_transitions)

      raise service_call.message if service_call.failure?
    end

    def all_status_transitions
      status_ids = Status.pluck(:id)
      to_every_status = status_ids.index_with { ["always"] }

      status_ids.index_with { to_every_status }
    end
  end
end
