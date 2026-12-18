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

module ResourceManagement
  module UserTimeline
    class EventsController < FeedsController
      def index
        allocations = allocations_by_principal.values.flatten
        preload_statuses_and_colors

        events = allocations.map { |allocation| event_for(allocation) }
        events.concat(working_day_background_events)
        events.concat(overbooked_background_events)
        events.concat(non_working_events)

        render json: { events: }
      end

      private

      # Users without a schedule are skipped, as their capacity is unknown.
      def overbooking
        @overbooking ||= ResourceAllocations::Overbooking.new(
          users: users.select { |user| scheduled_principal_ids.include?(user.id) }
        )
      end

      def overbooked?(allocation)
        overbooking.allocation_ids.include?(allocation.id)
      end

      def overbooked_dates_of(allocation)
        overbooking.dates_of(allocation)
      end

      def overbooked_background_events
        overbooking.dates_by_user_id.flat_map do |principal_id, dates|
          dates.slice_when { |previous, current| current != previous + 1 }.map do |run|
            {
              resourceId: principal_id,
              start: run.first.iso8601,
              end: (run.last + 1).iso8601, # FullCalendar treats the end as exclusive
              display: "background",
              classNames: ["op-rm-timeline-overbooked"]
            }
          end
        end
      end

      # The gaps between working-day runs (weekends, holidays, time off) are the
      # un-painted cell. `WorkingTimeCalendar#capacity_on` already returns zero
      # for all of those, so a positive capacity is exactly "the user works this
      # day".
      def working_day_background_events
        return [] unless visible_range

        calendars = ResourceAllocations::WorkingTimeCalendars.new(users:, range: visible_range)

        users.flat_map do |user|
          calendar = calendars.for(user)
          calendar ? working_day_background_events_for(user, visible_range, calendar) : []
        end
      end

      def working_day_background_events_for(user, range, calendar)
        working_day_runs(range, calendar).map do |run_start, run_end|
          {
            resourceId: user.id,
            start: run_start.iso8601,
            end: (run_end + 1).iso8601,
            display: "background",
            # Same white "active span" styling the work-package timeline uses for
            # a work package's start/due range (see _resource_management.sass).
            classNames: ["op-rm-timeline-active"]
          }
        end
      end

      def working_day_runs(range, calendar)
        runs = []
        run_start = nil

        range.each do |date|
          if calendar.capacity_on(date).positive?
            run_start ||= date
          elsif run_start
            runs << [run_start, date - 1]
            run_start = nil
          end
        end

        runs << [run_start, range.end] if run_start
        runs
      end

      def event_for(allocation)
        {
          id: allocation.id,
          resourceId: allocation.principal_id,
          start: allocation.start_date.iso8601,
          end: (allocation.end_date + 1).iso8601, # FullCalendar treats the end as exclusive
          extendedProps: {
            overbooked: overbooked?(allocation),
            editUrl: edit_url_for(allocation),
            html: render_bar(allocation)
          }
        }
      end

      def edit_url_for(allocation)
        return unless editable_ids.include?(allocation.id)

        edit_allocation_path(@project, allocation)
      end

      def editable_ids
        @editable_ids ||= ResourceAllocation.editable_ids(allocations_by_principal.values.flatten, current_user,
                                                          project: @project)
      end

      def render_bar(allocation)
        ResourcePlannerViews::UserTimeline::AllocationBarComponent
          .new(allocation:, overbooked: overbooked?(allocation), overbooked_dates: overbooked_dates_of(allocation),
               visible_work_package_ids:, project_names: visible_project_names)
          .render_in(view_context)
      end

      # A user's bars span projects, so those outside the current project name
      # their own. Only the projects the viewer may see are resolved; the rest stay
      # undisclosed.
      def visible_project_names
        @visible_project_names ||= begin
          project_ids = allocation_entities.map(&:project_id).uniq
          Project.visible(current_user).where(id: project_ids).where.not(id: @project).pluck(:id, :name).to_h
        end
      end

      # A user's allocations span every project they work in, so the subjects have
      # to be filtered against what the viewer may actually see.
      def visible_work_package_ids
        @visible_work_package_ids ||=
          WorkPackage.visible(current_user).where(id: allocation_entities.map(&:id)).pluck(:id).to_set
      end

      def allocation_entities
        @allocation_entities ||= allocations_by_principal.values.flatten
                                                         .select { |a| a.entity_type == "WorkPackage" }
                                                         .filter_map(&:entity)
      end

      def preload_statuses_and_colors
        ActiveRecord::Associations::Preloader
          .new(records: allocation_entities, associations: { status: :color })
          .call
      end

      def non_working_events
        return [] unless visible_range

        time_off_events(visible_range) + holiday_events(visible_range)
      end

      # The label counts the working days lost, matching the working-times admin
      # screens.
      def time_off_events(range)
        UserNonWorkingTime
          .where(user: users)
          .overlapping(range)
          .map do |time_off|
            non_working_event(
              time_off.user_id,
              time_off.start_date, time_off.end_date,
              I18n.t("label_x_working_days_time_off", count: time_off.working_days_count),
              icon: :"check-circle"
            )
          end
      end

      # Global holidays apply to everyone, so each one is emitted on every user's
      # row (FullCalendar attaches normal events to a single resource).
      def holiday_events(range)
        holidays = NonWorkingDay.for_dates(range).to_a
        return [] if holidays.empty?

        users.flat_map do |user|
          holidays.map do |holiday|
            non_working_event(user.id, holiday.date, holiday.date, holiday.name, icon: :sun)
          end
        end
      end

      def non_working_event(resource_id, start_date, end_date, label, icon:)
        {
          resourceId: resource_id,
          start: start_date.iso8601,
          end: (end_date + 1).iso8601, # FullCalendar treats the end as exclusive
          extendedProps: {
            html: render_non_working_bar(label, icon:)
          },
          classNames: ["op-rm-timeline-non-working"]
        }
      end

      def render_non_working_bar(label, icon:)
        ResourcePlannerViews::UserTimeline::NonWorkingBarComponent
          .new(label:, icon:)
          .render_in(view_context)
      end
    end
  end
end
