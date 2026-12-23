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
  module JiraAgileFields
    class Epic
      EPIC_NAME_SCHEMA = "com.pyxis.greenhopper.jira:gh-epic-label"

      def self.from_client(jira_client)
        keys = jira_client.fields
              .select { |field| field.dig("schema", "custom") == EPIC_NAME_SCHEMA }
              .pluck("id")
        new(keys)
      end

      def self.from_staged_fields(jira_import)
        keys = Import::JiraField.where(jira_import:)
            .where("payload #>> '{schema,custom}' = ?", EPIC_NAME_SCHEMA)
            .pluck(:origin_id)
        new(keys)
      end

      def initialize(keys)
        @keys = keys
      end

      def epic_issues(scope)
        return scope.none if @keys.empty?

        @keys.map { scope.where("payload -> 'fields' ->> ? IS NOT NULL", it) }.reduce(:or)
      end
    end
  end
end
