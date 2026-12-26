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
  class TaskRowComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers

    def initialize(work_package:, user:, view:, linked_work_package: nil, text_anchor: nil, reminder: nil, bucket: nil)
      super()
      @work_package = work_package
      @linked_work_package = linked_work_package
      @text_anchor = text_anchor
      @reminder = reminder
      @user = user
      @view = view
      @bucket = bucket
    end

    private

    attr_reader :work_package, :linked_work_package, :text_anchor, :reminder, :user, :view, :bucket

    delegate :meeting_command, :closed?, :overdue?, to: :task, private: true

    def task
      @task ||= Task.new(work_package, user:)
    end

    def deferred_until = (work_package.todo_placement.deferred_until if bucket == Placement::DEFERRED)

    def defer_path(date) = defer_planner_task_path(work_package, date:, view: view.param)

    def move_path(to) = move_planner_task_path(work_package, to:, view: view.param)

    def move_form_arguments = { method: :patch, data: { turbo_stream: true } }

    def delete_form_arguments = { method: :delete, data: { turbo_stream: true, turbo_confirm: t(:text_are_you_sure) } }

    def notes
      @notes ||= helpers.strip_tags(helpers.format_text(work_package, :description)).squish
    end

    def new_meeting_path
      new_dialog_meetings_path(title: meeting_command.title, participant_ids: meeting_command.participants.map(&:id))
    end

    def toggle_button_arguments
      {
        icon: closed? ? :"check-circle-fill" : :circle,
        color: closed? ? :success : :muted,
        scheme: :invisible,
        size: :small,
        type: :submit,
        aria: { label: closed? ? t("planner.mark_open") : t("planner.mark_done") },
        test_selector: "planner-toggle"
      }
    end

    def subject_link_arguments
      {
        href: edit_dialog_planner_task_path(work_package, view: view.param),
        **subject_color,
        data: { controller: "async-dialog" },
        font_weight: :semibold
      }
    end

    # A to-do added without a text of its own is named after its work package.
    def subject_color
      return { color: :danger } if overdue?

      { scheme: closed? ? :secondary : :primary }
    end

    def linked_subject_shown? = linked_work_package.subject != work_package.subject

    def subject_text(text) = closed? ? helpers.content_tag(:s, text) : text
  end
end
