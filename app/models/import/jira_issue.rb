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
  class JiraIssue < ApplicationRecord
    self.table_name = "jira_issues"

    belongs_to :jira_import, class_name: "Import::JiraImport"
    belongs_to :jira_project, class_name: "Import::JiraProject"

    scope :with_field_set, ->(field) { where("jira_issues.payload -> 'fields' ->> ? !~ '^[[:space:]]*$'", field) }
    scope :with_votes, -> { where("(jira_issues.payload #>> '{fields,votes,votes}')::integer > 0") }
    scope :with_worklogs, -> { where("jsonb_array_length(jira_issues.payload #> '{fields,worklog,worklogs}') > 0") }
  end
end
