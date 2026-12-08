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
  class JiraOpenProjectReference < ApplicationRecord
    self.table_name = "jira_open_project_references"

    # Raised when a reference dangles, i.e. the entity it points at no longer exists
    class LegNotFoundError < StandardError; end

    belongs_to :jira_import, class_name: "Import::JiraImport"

    scope :created, -> { where(uses_existing: false) }
    scope :for_jira_leg, ->(jira_leg) { where(jira_entity_class: jira_leg.class.to_s, jira_entity_id: jira_leg.id) }

    def self.add(op_leg:, jira_leg:, uses_existing:)
      insert_all(
        [
          { op_entity_id: op_leg.id,
            op_entity_class: op_leg.class.to_s,
            jira_entity_id: jira_leg&.id,
            jira_entity_class: jira_leg&.class&.to_s,
            uses_existing: }
        ],
        unique_by: %i[jira_import_id op_entity_id op_entity_class]
      )
    end

    def self.find_op_leg(jira_leg)
      for_jira_leg(jira_leg).first&.op_leg
    end

    def self.find_op_leg!(jira_leg)
      op_leg = find_op_leg(jira_leg)

      return op_leg if op_leg

      message = "Reference was expected to be found, but it was not. #{jira_leg.class} with id #{jira_leg.id}"

      raise ActiveRecord::RecordNotFound, message
    end

    def self.find_op_leg_by_name!(klass, name)
      named(klass, name).where(id: op_leg_ids(klass)).first!
    end

    def self.find_or_create_op_leg_by_name(klass, name, jira_leg:)
      key = "jira_import_create_#{klass.name.underscore}_#{name.downcase}"

      transaction do
        OpenProject::Mutex.with_advisory_lock(klass, key, blocking: true, transaction: true) do
          existing = named(klass, name).first
          Rails.logger.debug { existing ? "Found existing #{klass.name}" : "Creating #{klass.name}" }
          record = existing || yield
          add(op_leg: record, jira_leg:, uses_existing: existing.present?)
          record
        end
      end
    end

    # Ignores case, like the unique indexes on the names of types, statuses, priorities and labels.
    def self.named(klass, name) = klass.where("LOWER(name) = LOWER(?)", name)
    private_class_method :named

    def self.op_leg_ids(klass)
      where(op_entity_class: klass.name).select("op_entity_id::bigint")
    end
    private_class_method :op_leg_ids

    def op_leg
      op_entity_class&.constantize&.find(op_entity_id)
    rescue ActiveRecord::RecordNotFound
      raise LegNotFoundError, "#{op_entity_class} with id #{op_entity_id} not found!"
    end

    def jira_leg
      jira_entity_class&.constantize&.find(jira_entity_id)
    rescue ActiveRecord::RecordNotFound
      raise LegNotFoundError, "#{jira_entity_class} with id #{jira_entity_id} not found!"
    end
  end
end
