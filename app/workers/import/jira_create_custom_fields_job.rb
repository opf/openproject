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
  class JiraCreateCustomFieldsJob < ApplicationJob
    include Import::JiraOpenProjectReferenceCreation
    include ::Import::JiraCreateProjectJob::JiraImportCustomFields
    include Import::JiraJobLogging

    self.jira_object_type = "customField"

    def text
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title")
    end

    # Creates the OP custom fields for the whole import run, before the per-project jobs fan out.
    def perform(jira_import_id)
      @jira_import = Import::JiraImport.find(jira_import_id)
      @jira_id = @jira_import.jira.id
      @system_user = User.system

      build_custom_field_registry
      store_custom_field_mapping
      create_system_field_custom_fields
      log_unsupported_custom_fields
    end

    private

    def log_unsupported_custom_fields
      Import::JiraField
        .where(jira_import_id: @jira_import.id, origin_id: collect_used_jira_field_ids)
        .reject { |jira_field| supported_custom_field?(jira_field) }
        .each { |jira_field| log_unsupported_custom_field(jira_field) }
    end

    def supported_custom_field?(jira_field)
      JiraCreateProjectJob::JiraImportCustomFieldBuilder.supported?(jira_field) ||
        jira_field.payload.dig("schema", "custom") == Import::JiraSprintValueParser::SPRINT_FIELD_SCHEMA
    end

    def log_unsupported_custom_field(jira_field)
      schema = jira_field.payload["schema"] || {}
      field_type = schema["custom"] || schema["type"]
      with_log_context(jira_object_id_or_name: jira_field.origin_id) do
        Rails.logger.warn "Skipping custom field '#{jira_field.payload['name']}' of unsupported type '#{field_type}'"
      end
    end
  end
end
