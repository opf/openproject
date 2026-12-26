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
  # What a work package keeps the user busy with: their own to-dos about it, and the discussions of its texts.
  class WorkPackageTodosComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers
    include OpTurbo::Streamable

    def initialize(work_package:, user:)
      super()

      @work_package = work_package
      @user = user
    end

    private

    attr_reader :work_package, :user

    def links
      @links ||= TaskLink
                   .accessible_to(user)
                   .where(work_package:)
                   .includes(task: :status)
                   .order(:id)
                   .partition { !it.task.closed? }
                   .flatten
    end

    def open_count = links.count { !it.task.closed? }

    def text_anchors = @text_anchors ||= TextAnchor.by_task_id(user:, tasks: links.map(&:task))

    def reminders
      @reminders ||= Reminder
                       .upcoming_and_visible_to(user)
                       .where(remindable_id: links.map(&:task_id))
                       .index_by(&:remindable_id)
    end

    def discussions
      @discussions ||= Discussion
                         .visible(user)
                         .where(work_package:)
                         .includes(:user, :participants, :messages, text_anchor: { discussion: :work_package })
                         .order(:id)
                         .partition { !it.resolved? }
                         .flatten
    end

    def unresolved_count = discussions.count { !it.resolved? }

    def toggle_button_arguments(task)
      {
        icon: task.closed? ? :"check-circle-fill" : :circle,
        color: task.closed? ? :success : :muted,
        scheme: :invisible,
        size: :small,
        type: :submit,
        aria: { label: task.closed? ? t("planner.mark_open") : t("planner.mark_done") },
        test_selector: "planner-toggle"
      }
    end
  end
end
