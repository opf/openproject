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

module Projects::Costs
  extend ActiveSupport::Concern

  LOGGED_TIME_REDUCES_REMAINING_WORK_OPTIONS = %w[never always ask].freeze

  included do
    has_many :rates, class_name: "HourlyRate" # rubocop:disable Rails/HasManyOrHasOneDependent
    has_many :cost_types_projects, dependent: :delete_all
    has_many :cost_types, through: :cost_types_projects

    store_attribute :settings, :logged_time_reduces_remaining_work, :string
    store_attribute :settings, :remaining_work_read_only, :boolean
    store_attribute :settings, :time_entry_reduces_remaining_work_by_default, :boolean

    validates :logged_time_reduces_remaining_work,
              inclusion: { in: LOGGED_TIME_REDUCES_REMAINING_WORK_OPTIONS },
              allow_nil: true
  end

  def logged_time_reduces_remaining_work_never?
    logged_time_reduces_remaining_work.nil? || logged_time_reduces_remaining_work == "never"
  end

  def logged_time_reduces_remaining_work_always?
    logged_time_reduces_remaining_work == "always"
  end

  def logged_time_reduces_remaining_work_ask?
    logged_time_reduces_remaining_work == "ask"
  end

  def remaining_work_read_only?
    super && !logged_time_reduces_remaining_work_never?
  end

  def costs_enabled?
    module_enabled?(:costs)
  end

  def cost_types_available?
    return @cost_types_available if defined?(@cost_types_available)

    @cost_types_available = CostType.available_for_project(self).active.exists?
  end
end
