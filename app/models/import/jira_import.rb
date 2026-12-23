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
  class JiraImport < ApplicationRecord
    include Import::JiraOpenProjectReferenceCreation

    self.table_name = "jira_imports"

    belongs_to :jira, class_name: "Import::Jira"
    belongs_to :author, class_name: "User"

    has_many :transitions,
             class_name: "Import::JiraImportTransition",
             autosave: false,
             dependent: :destroy

    has_many :job_cursors,
             class_name: "Import::JiraImportJobCursor",
             dependent: :destroy

    def state_machine
      Import::JiraImportStateMachine.new(
        self,
        transition_class: Import::JiraImportTransition,
        association_name: :transitions
      )
    end

    delegate :can_transition_to?,
             :current_state,
             :history,
             :last_transition,
             :last_transition_to,
             :transition_to!,
             :transition_to,
             :in_state?,
             :running?,
             :state_equal_or_after?,
             :state_equal_or_before?,
             :state_after?,
             :state_before?,
             :deletable?,
             to: :state_machine

    delegate :client,
             :exclude_resolution_fields?,
             to: :jira

    def find_op_leg(jira_leg)
      Import::JiraOpenProjectReference
        .where(jira_entity_class: jira_leg.class.to_s,
               jira_entity_id: jira_leg.id,
               jira_import_id: id)
        .first
        &.op_leg
    end

    def find_op_leg!(jira_leg)
      op_leg = find_op_leg(jira_leg)

      return op_leg if op_leg

      message = "Reference was expected to be found, but it was not. #{jira_leg.class} with id #{jira_leg.id}"

      raise ActiveRecord::RecordNotFound, message
    end

    def op_legs(klass) = klass.where(id: op_leg_ids(klass))

    def find_op_leg_by_name!(klass, name)
      named(op_legs(klass), name).first!
    end

    def find_or_create_op_leg_by_name(klass, name, jira_leg:)
      key = "jira_import_create_#{klass.name.underscore}_#{name.downcase}"

      transaction do
        OpenProject::Mutex.with_advisory_lock(klass, key, blocking: true, transaction: true) do
          existing = named(klass, name).first
          Rails.logger.debug { existing ? "Found existing #{klass.name}" : "Creating #{klass.name}" }
          record = existing || yield
          create_reference!(op_leg: record, jira_leg:, jira_import: self, uses_existing: existing.present?)
          record
        end
      end
    end

    def status_name(jira_status_name, jira_resolution_name)
      return jira_status_name if jira_resolution_name.blank? || exclude_resolution_fields?

      "#{jira_status_name} - #{jira_resolution_name}"
    end

    # The statuses of the workflow an issue type has in a Jira project, by their Jira ids.
    def workflow_status_ids(jira_project_id, jira_issue_type_id)
      selected.dig("workflow_status_ids", jira_project_id, jira_issue_type_id) || []
    end

    def find_jira_leg(op_leg)
      Import::JiraOpenProjectReference
        .where(op_entity_class: op_leg.class.to_s,
               op_entity_id: op_leg.id,
               jira_import_id: id)
        .first
        &.jira_leg
    end

    def project_ids
      (projects || []).pluck("id")
    end

    def last_changed_at
      last_transition&.created_at || updated_at
    end

    # rubocop:disable-next Metrics/AbcSize
    def destroy_jira_objects
      Import::JiraAttachment.where(jira_import_id: id).destroy_all
      Import::JiraBoard.where(jira_import_id: id).destroy_all
      Import::JiraField.where(jira_import_id: id).destroy_all
      Import::JiraIssue.where(jira_import_id: id).destroy_all
      Import::JiraIssueType.where(jira_import_id: id).destroy_all
      Import::JiraPriority.where(jira_import_id: id).destroy_all
      Import::JiraProject.where(jira_import_id: id).destroy_all
      Import::JiraSprint.where(jira_import_id: id).destroy_all
      Import::JiraStatus.where(jira_import_id: id).destroy_all
      Import::JiraUser.where(jira_import_id: id).destroy_all
      Import::JiraVersion.where(jira_import_id: id).destroy_all
    end

    def set_job_cursor(job, cursor)
      Import::JiraImportJobCursor.upsert(
        {
          jira_import_id: id,
          job_class: job.class.to_s,
          arguments: job.arguments,
          cursor: cursor
        },
        unique_by: %i[jira_import_id job_class arguments]
      )
    end

    def get_job_cursor(active_job)
      job_cursors
        .where(job_class: active_job.class.to_s)
        .where("arguments = ?::jsonb",
               active_job.serialize["arguments"].to_json)
        .pick(:cursor)
    end

    private

    # Ignores case, like the unique indexes on the names of types, statuses and priorities.
    def named(klass, name) = klass.where("LOWER(name) = LOWER(?)", name)

    def op_leg_ids(klass)
      Import::JiraOpenProjectReference
        .where(jira_import_id: id, op_entity_class: klass.name)
        .select("op_entity_id::bigint")
    end
  end
end
