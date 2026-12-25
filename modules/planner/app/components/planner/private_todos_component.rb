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
  class PrivateTodosComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers
    include OpTurbo::Streamable

    def initialize(work_package:, user:)
      super()
      @work_package = work_package
      @user = user
    end

    def render?
      OpenProject::FeatureDecisions.planner_active? && user.logged? && !work_package.project.personal_workspace?
    end

    private

    attr_reader :work_package, :user

    def tasks
      @tasks ||= TaskLink
                   .private_tasks(user:, work_package:)
                   .includes(:status)
                   .order(WorkPackage.arel_table[:due_date].asc.nulls_last, :id)
                   .to_a
    end

    def text_anchors = @text_anchors ||= TextAnchor.by_task_id(user:, tasks:)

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
