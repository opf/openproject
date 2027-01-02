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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Backlogs
  module SprintReports
    module Widgets
      class VelocityChart < Grids::WidgetComponent
        include CustomElementHelper
        include Backlogs::CommonHelper

        param :sprint
        param :project

        def title
          t(".title")
        end

        def wrapper_arguments
          { full_width: true }
        end

        def render?
          sprint.date_range_set? &&
            !project.estimation_unit_none? &&
            !project.allow_multiple_active_sprints? &&
            user_allowed?(:view_sprints)
        end

        def chart_data
          {
            unit:,
            labels: velocity.sprints.map(&:name),
            datasets:,
            average: velocity.average&.round(estimation_unit_time? ? 2 : 1),
            averageLabel: t(".average_legend"),
            yAxisTitle: t(".y_axis_title.#{unit}"),
            summary:
          }
        end

        def velocity_label
          t(".velocity", sprint: sprint.name)
        end

        def average?
          !velocity.average.nil?
        end

        def average_label
          t(".average", count: velocity.preceding_sprints.size)
        end

        def formatted_velocity
          if estimation_unit_time?
            DurationConverter.output(velocity.velocity)
          else
            story_points(velocity.velocity.round)
          end
        end

        def formatted_average
          if estimation_unit_time?
            DurationConverter.output(velocity.average)
          else
            story_points(rounded_average)
          end
        end

        private

        def estimation_unit_time? = project.estimation_unit_time?

        def unit = estimation_unit_time? ? :time : :story_points

        def velocity
          @velocity ||= ::Sprints::Velocity.new(sprint, project)
        end

        def datasets
          [
            { label: t(".committed"), data: velocity.committed.map { round(it) } },
            { label: t(".completed"), data: velocity.completed.map { round(it) } }
          ]
        end

        def round(value)
          estimation_unit_time? ? value.round(2) : value.round
        end

        def summary
          chart = t(".summary.#{unit}", count: velocity.sprints.size)
          average? ? "#{chart} #{t('.summary_average', average: summarized_average)}" : chart
        end

        def summarized_average
          return formatted_average if estimation_unit_time?

          t(".summary_story_points", count: velocity.average, value: rounded_average)
        end

        def rounded_average
          helpers.number_with_precision(velocity.average, precision: 1, strip_insignificant_zeros: true)
        end

        def story_points(value)
          t(".story_points", value:)
        end
      end
    end
  end
end
