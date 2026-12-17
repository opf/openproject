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

# rubocop:disable Style/ClassCheck
#   Prefer `kind_of?` over `is_a?` because it reads well before vowel and consonant sounds.
#   E.g.: `relation.kind_of? ActiveRecord::Relation`

# In the context of the baseline-comparison feature, this module adds the `at_timestamp`
# scope to the journal data classes, which carry the validity period.
#
# Usage:
#
#     Journal::WorkPackageJournal.where(journable_id: work_package.id).at_timestamp(1.year.ago)
#
# See also:
#
# - https://github.com/opf/openproject/pull/11243
# - https://community.openproject.org/projects/openproject/work_packages/26448
#
module Journal::Timestamps
  extend ActiveSupport::Concern

  class_methods do
    # Select all journal data rows that are the most current at the given timestamp
    # for their respective journables.
    #
    # Suppose, all journables have three journals: One for Monday, one for Wednesday,
    # one for Friday.
    #
    # `at_timestamp(before_monday)` will return none
    # `at_timestamp(monday)` will return the Monday journals
    # `at_timestamp(tuesday)` will return the Monday journals
    # `at_timestamp(wednesday)` will return the Wednesday journals
    # `at_timestamp(thursday)` will return the Wednesday journals
    # `at_timestamp(friday)` will return the Friday journals
    #
    # You may use this to find the data row that represents the state of
    # a journable at a given timestamp.
    #
    def at_timestamp(timestamp)
      unless timestamp.kind_of? Timestamp or timestamp.kind_of? ActiveSupport::TimeWithZone or timestamp.kind_of? DateTime
        raise ArgumentError, "Expected timestamp to be a Timestamp, an ActiveSupport::TimeWithZone, or a DateTime"
      end

      timestamp = timestamp.to_time if timestamp.kind_of? Timestamp
      timestamp = timestamp.in_time_zone if timestamp.kind_of? DateTime

      # By default rails will chop off the timezone from a date time parameter and just let
      # postgresql to use the db session's timezone, which can be different from UTC.
      # Pass the timestamp as a string including the UTC timezone explicitly, to the query
      # in order to force postgres to use UTC instead of the session's timezone.

      timestamp = timestamp.utc.to_s
      period = "#{table_name}.validity_period"

      # Spelled out with the bounds instead of `@>`: the planner otherwise picks the exclusion
      # constraint's gist index on its non-leading column, which is much slower than the btree
      # indexes the other conditions can use.
      # https://community.openproject.org/wp/PERF-14
      where(OpenProject::SqlSanitization.sanitize(<<~SQL.squish, timestamp:))
        lower(#{period}) <= timestamp with time zone :timestamp
        AND (upper_inf(#{period}) OR upper(#{period}) > timestamp with time zone :timestamp)
      SQL
    end
  end
end

# rubocop:enable Style/ClassCheck
