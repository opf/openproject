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

# Controls how changes are journalized.
#
# By default, changes create a new journal entry. This configuration allows
# merging changes into existing journals instead:
#
#   # Merge changes into all existing journals (from first to last)
#   Journal::AggregationConfiguration.with(:from_first) do
#     work_package.update(parent_id: parent.id)
#   end
#
#   # Merge changes into the last journal only
#   Journal::AggregationConfiguration.with(:to_last) do
#     work_package.update(some_attribute: value)
#   end
#
# When merging, no new journal is created. Instead, the target journal(s)'
# data snapshot(s) are updated to reflect the current state of the journable.
class Journal::AggregationConfiguration < Journal::Configuration
  MODES = %i[from_first to_last].freeze

  class << self
    def default_value = nil

    def with(mode)
      raise ArgumentError, "Invalid mode: #{mode}. Must be one of: #{MODES.join(', ')}" unless MODES.include?(mode)

      super
    end

    def mode
      active?
    end

    def merge_from_first?
      mode == :from_first
    end

    def merge_to_last?
      mode == :to_last
    end

    def merging?
      mode.present?
    end
  end
end
