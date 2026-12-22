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

# Updates journal data snapshots without creating new journal entries.
#
# Use this during imports or migrations to control how changes appear in
# the activity log.
#
# Modes:
#
#   :all_snapshots - Updates ALL existing snapshots. The change will NOT
#                    appear in the activity because all journals will have
#                    the same value (no diff between them).
#
#   :last_snapshot - Updates only the LAST snapshot. The change WILL appear
#                    in the last activity entry as a diff between the last
#                    journal and its predecessor.
#
# Examples:
#
#   # Change does not appear in activity entries
#   Journal::SilentUpdateConfiguration.with(:all_snapshots) do
#     work_package.update(some_attribute: value)
#   end
#
#   # Change appears in the last activity entry
#   Journal::SilentUpdateConfiguration.with(:last_snapshot) do
#     work_package.update(some_attribute: value)
#   end
class Journal::SilentUpdateConfiguration < Journal::Configuration
  MODES = %i[all_snapshots last_snapshot].freeze

  class << self
    def default_value = nil

    def with(mode)
      raise ArgumentError, "Invalid mode: #{mode}. Must be one of: #{MODES.join(', ')}" unless MODES.include?(mode)

      super
    end
  end
end
