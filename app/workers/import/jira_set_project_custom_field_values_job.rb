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
  # Makes the values a Jira field offers in a project available in the imported project. Has to run before the project's
  # work packages are created, as they cannot hold values that are not available in their project.
  class JiraSetProjectCustomFieldValuesJob < ApplicationJob
    include Import::JiraOpenProjectReferenceCreation
    include ::Import::JiraCreateProjectJob::JiraImportCustomFields
    include Import::JiraJobLogging

    self.jira_object_type = "customField"

    def text
      jira_project_name = Import::JiraProject.find(arguments[1]).payload["name"]
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title", jira_project_name:)
    end

    def perform(jira_import_id, jira_project_id)
      @jira_import = Import::JiraImport.find(jira_import_id)
      @system_user = User.system
      jira_project = Import::JiraProject.find(jira_project_id)
      project = @jira_import.find_op_leg!(jira_project)

      project_specific_value_ids(build_custom_field_registry, jira_project).each do |custom_field, value_ids|
        with_log_context(jira_object_id_or_name: custom_field.name) do
          set_usable_values(custom_field, project, value_ids)
        end
      end
    end

    private

    def set_usable_values(custom_field, project, value_ids)
      # EmptyContract is used to import the same data on every plan
      service_call = CustomFields::ProjectSpecificValues::ReplaceService
                       .new(user: @system_user, model: custom_field, contract_class: EmptyContract)
                       .call(project:, value_ids:)

      raise service_call.message if service_call.failure?
    end
  end
end
