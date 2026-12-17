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
    class StoryPoints
      FIELD_NAME = "Story Points"
      RANGE = 0..9_999

      def self.field?(jira_field)
        jira_field.payload["name"].to_s.casecmp?(FIELD_NAME) && jira_field.payload.dig("schema", "type") == "number"
      end

      def self.from_staged_fields(jira_import)
        keys = Import::JiraField
          .where(jira_import:)
          .where("payload ->> 'name' ILIKE ?", FIELD_NAME)
          .where("payload #>> '{schema,type}' = 'number'")
          .pluck(:origin_id)
        new(keys)
      end

      def initialize(keys)
        @keys = keys
      end

      def value(jira_issue)
        raw = raw_value(jira_issue)
        return unless raw

        float = raw.to_f.round(6)
        points = float.ceil
        return warn_out_of_range(raw) unless points.in?(RANGE)

        Rails.logger.warn "Rounded story points #{raw} to #{points}" if points > float
        points
      end

      private

      def raw_value(jira_issue)
        @keys
          .lazy
          .filter_map { jira_issue.payload.dig("fields", it) }
          .first
      end

      def warn_out_of_range(raw)
        Rails.logger.warn "Skipping story points #{raw} outside of #{RANGE}"
        nil
      end
    end
  end
end
