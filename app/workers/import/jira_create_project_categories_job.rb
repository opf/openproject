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
  class JiraCreateProjectCategoriesJob < ProgressableJob
    include Import::JiraOpenProjectReferenceCreation
    include Import::JiraProjectIssuesJob
    include Import::JiraJobUtils
    include Import::JiraJobLogging

    self.jira_object_type = "component"

    def text
      jira_project_name = Import::JiraProject.find(arguments[1]).payload["name"]
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title", jira_project_name:)
    end

    def progress
      jira_import = Import::JiraImport.find(arguments[0])
      cursor = jira_import.get_job_cursor(self)
      return { current: 0, total: 0, percentage: 0 } if cursor.blank?

      components = components_scope(jira_import.id, arguments[1])
      progress_from_cursor(components, cursor)
    end

    def build_enumerator(jira_import_id, jira_project_id, cursor:)
      jira_project = jira_project(jira_project_id)
      @jira_import = Import::JiraImport.find(jira_import_id)
      @system_user = User.system

      @project = JiraOpenProjectReference.find_by!(
        jira_entity_id: jira_project.id,
        jira_entity_class: jira_project.class.to_s
      ).op_leg

      cursor ||= @jira_import.get_job_cursor(self)
      enumerator_builder.active_record_on_records(
        components_scope(jira_import_id, jira_project_id),
        cursor:
      )
    end

    def each_iteration(jira_component, _jira_import_id, _jira_project_id)
      payload = jira_component.payload
      component_name = payload.fetch("name")

      with_log_context(jira_object_id_or_name: component_name) do
        ActiveRecord::Base.transaction do
          assigned_to = find_default_assignee(payload)
          category, uses_existing = find_or_create_category(component_name, assigned_to)

          create_reference!(
            op_leg: category,
            jira_leg: jira_component,
            jira_import: @jira_import,
            uses_existing:
          )

          @jira_import.set_job_cursor(self, jira_component.id)
        end
      end
    end

    private

    def components_scope(jira_import_id, jira_project_id)
      Import::JiraComponent.where(jira_import_id:, jira_project_id:)
    end

    def progress_from_cursor(scope, cursor)
      total = scope.count
      current = scope.where(id: ..cursor).count
      percentage = total.zero? ? 100.0 : (current.to_f / total * 100).round(2)
      { current:, total:, percentage: }
    end

    def find_default_assignee(payload)
      assignee_type = payload["assigneeType"]
      return unless assignee_type == "COMPONENT_LEAD"

      lead_user_key = payload.dig("lead", "key")
      if lead_user_key.blank?
        Rails.logger.warn "Component has assigneeType COMPONENT_LEAD but no lead user key, " \
                          "category created without default assignee"
        return
      end

      user = find_imported_user(lead_user_key)
      if user.nil?
        Rails.logger.warn "Component lead user '#{lead_user_key}' not found in import, " \
                          "category created without default assignee"
        return
      end

      @project_role ||= Role.find_by!(name: "JiraMember")
      create_members(@project, user)
      @project.principals.reset
      user
    end

    def find_or_create_category(name, assigned_to)
      existing = Category.where(project: @project).find_by("LOWER(name) = LOWER(?)", name)

      if existing
        Rails.logger.debug { "Found existing category '#{existing.name}'" }
        if existing.name != name
          Rails.logger.warn "Merging Jira component \"#{name}\" into existing category \"#{existing.name}\""
        end
        [existing, true]
      else
        Rails.logger.debug "Creating category"
        category = Category.new(project: @project, name:, assigned_to:)
        category.save!(context: :import)
        [category, false]
      end
    end
  end
end
