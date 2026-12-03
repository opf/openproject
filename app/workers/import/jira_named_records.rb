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
  # Stage 5 creates the import's types, statuses and priorities and the later stages look them up, so both match them
  # by name the same way: ignoring case, like the unique indexes on their names.
  module JiraNamedRecords
    module_function

    def find_or_create(klass, name, jira_leg:, jira_import:, &create)
      ApplicationRecord.transaction do
        existing = find(klass, name)
        record = existing || create_named(klass, &create)
        JiraOpenProjectReferenceCreation.create_reference!(op_leg: record, jira_leg:, jira_import:,
                                                           uses_existing: existing.present?)
        record
      end
    end

    def find(klass, name)
      record = named(klass, name).first
      Rails.logger.debug { "Found existing #{klass.name}" } if record
      record
    end

    def find!(klass, name) = named(klass, name).first!

    def status_name(jira_status_name, jira_resolution_name, exclude_resolution:)
      return jira_status_name if jira_resolution_name.blank? || exclude_resolution

      "#{jira_status_name} - #{jira_resolution_name}"
    end

    def named(klass, name) = klass.where("LOWER(name) = LOWER(?)", name)

    def create_named(klass)
      Rails.logger.debug { "Creating #{klass.name}" }
      yield
    end

    private_class_method :find, :named, :create_named
  end
end
