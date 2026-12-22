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

module ResourceAllocations
  # Expects a positive `total_hours`; callers render their own placeholder otherwise.
  class HoursProgressComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers

    def initialize(value_hours:, total_hours:, title: nil)
      super

      @value_hours = value_hours
      @total_hours = total_hours
      @title = title
    end

    private

    attr_reader :value_hours, :total_hours, :title

    def ratio
      ((value_hours.to_f / total_hours) * 100).round
    end

    def bar_percentage
      ratio.clamp(0, 100)
    end

    def bar_color
      if ratio > 100
        :danger_emphasis
      elsif ratio == 100
        :success_emphasis
      else
        :accent_emphasis
      end
    end

    def summary
      t("resource_management.allocation.summary",
        allocated: hours_label(value_hours),
        scheduled: hours_label(total_hours))
    end

    def percentage_label
      helpers.number_to_percentage(ratio, precision: 0)
    end

    def hours_label(hours)
      t("resource_management.allocation.hours",
        value: helpers.number_with_precision(hours, precision: 1, strip_insignificant_zeros: true))
    end
  end
end
