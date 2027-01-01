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
  class JiraCreateMigrationJournalsJob < ProgressableJob
    include Import::JiraJobLogging

    def text
      jira_project_name = Import::JiraProject.find(arguments[1]).payload["name"]
      I18n.t(:"admin.jira.run.jobs.#{self.class.to_s.demodulize}.title", jira_project_name:)
    end

    def progress
      jira_import = Import::JiraImport.find(arguments[0])
      cursor = jira_import.get_job_cursor(self)
      return { current: 0, total: 0, percentage: 0 } if cursor.blank?

      calculate_progress(work_packages_scope(jira_import, arguments[1]), cursor)
    end

    def calculate_progress(work_packages, cursor)
      total = work_packages.count
      current = work_packages.where(id: ..cursor).count
      percentage = total.zero? ? 100.0 : (current.to_f / total * 100).round(2)
      { current:, total:, percentage: }
    end

    def build_enumerator(jira_import_id, jira_project_id, cursor:)
      @jira_import = Import::JiraImport.find(jira_import_id)
      @project = find_project(jira_project_id)

      cursor ||= @jira_import.get_job_cursor(self)
      enumerator_builder.active_record_on_records(
        work_packages_scope(@jira_import, jira_project_id),
        cursor:
      )
    end

    def each_iteration(work_package, _jira_import_id, _jira_project_id)
      with_log_context(work_package_id: work_package.id) do
        Journal::NotificationConfiguration.with(false) do
          Journal::EventConfiguration.with(false) do
            ActiveRecord::Base.transaction do
              add_migration_journal(work_package)
              @jira_import.set_job_cursor(self, work_package.id)
            end
          end
        end
      end
    end

    private

    def add_migration_journal(work_package)
      # The work package's updated_at holds the original Jira timestamp (preserved through earlier stages)
      jira_updated_at = work_package.updated_at

      # Set updated_at to current time for journal creation (journals inherit timestamps from journable)
      work_package.update_column(:updated_at, Time.current)

      # Clear any existing journal attributes from previous operations (add_journal uses ||=)
      work_package.journal_user = nil
      work_package.journal_notes = nil
      work_package.journal_cause = nil
      work_package.journal_internal = nil

      work_package.add_journal(user: User.system, notes: "", cause: Journal::CausedByImport.new(migrated: true))
      work_package.save_journals

      # Restore the original Jira timestamp
      work_package.update_column(:updated_at, jira_updated_at)
    end

    def find_project(jira_project_id)
      jira_project = Import::JiraProject.find(jira_project_id)
      JiraOpenProjectReference.find_by!(
        jira_entity_id: jira_project.id,
        jira_entity_class: jira_project.class.to_s
      ).op_leg
    end

    def work_packages_scope(jira_import, jira_project_id)
      project = find_project(jira_project_id)
      WorkPackage
        .where(project:)
        .where(origin_source: "jira_data_center", origin_host: jira_import.jira.url)
    end
  end
end
