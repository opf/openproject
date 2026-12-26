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

module Planner
  class TaskForm < ApplicationForm
    form do |f|
      f.hidden(name: :work_package_id, value: @work_package.id) if @work_package

      f.text_field(
        name: :subject,
        label: I18n.t("planner.task_form.subject"),
        value: @task&.subject,
        **subject_hints,
        autocomplete: "off",
        autofocus: true
      )

      unless @work_package || @task
        f.work_package_autocompleter(
          name: :work_package_id,
          label: I18n.t("planner.task_form.work_package"),
          caption: I18n.t("planner.task_form.work_package_caption"),
          autocomplete_options: {
            focusDirectly: false,
            dropdownPosition: "bottom",
            appendTo: "##{@dialog_id}",
            filters: work_package_filters,
            data: { test_selector: "planner-work-package-autocompleter" }
          }
        )
      end

      f.rich_text_area(
        name: :description,
        label: I18n.t("planner.task_form.description"),
        value: @task&.description,
        rich_text_options: { showAttachments: false, primerized: true }
      )

      f.single_date_picker(
        name: :due_date,
        label: I18n.t("planner.task_form.due_date"),
        value: @task&.due_date.to_s,
        leading_visual: { icon: :calendar },
        datepicker_options: { inDialog: @dialog_id }
      )

      f.group(layout: :horizontal) do |reminder|
        reminder.single_date_picker(
          name: :remind_at_date,
          label: I18n.t("planner.task_form.reminder"),
          value: @remind_at&.to_date.to_s,
          leading_visual: { icon: :bell },
          datepicker_options: { inDialog: @dialog_id }
        )

        reminder.text_field(
          name: :remind_at_time,
          type: :time,
          label: I18n.t("planner.task_form.reminder_time"),
          value: @remind_at&.strftime("%H:%M") || RemindService::DEFAULT_TIME
        )
      end
    end

    def initialize(dialog_id:, planner_project: nil, work_package: nil, task: nil, reminder: nil)
      super()
      @dialog_id = dialog_id
      @task = task
      @remind_at = reminder&.remind_at&.in_time_zone(User.current.time_zone)
      @planner_project = planner_project
      @work_package = work_package
    end

    private

    def subject_hints
      if @work_package
        { placeholder: I18n.t("planner.task_form.note_placeholder"), caption: I18n.t("planner.task_form.note_caption") }
      else
        { placeholder: I18n.t("planner.task_form.placeholder") }
      end
    end

    # Open work packages, without the user's own to-dos.
    def work_package_filters
      [
        { name: "status", operator: Queries::Operators::OpenWorkPackages.symbol, values: [] },
        { name: "project", operator: "!", values: [@planner_project.id.to_s] }
      ]
    end
  end
end
