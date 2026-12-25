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
  # The to-dos created from a passage of a work package's text, shown right where that passage is.
  class TextTodosController < ApplicationController
    include OpTurbo::ComponentStream
    include Planner::RequestContext

    CHANGED_EVENT = "op-dispatched:planner-text-todos-changed"

    # Looked up on every work package, which is no reason to create the user's space.
    skip_before_action :require_planner_project, :authorize_in_planner, only: :index

    authorization_checked! :index, :show, :update, :comment

    before_action :find_link, except: :index

    def index
      work_package = WorkPackage.visible(current_user).find_by_display_id(params[:work_package_id].to_s)

      if work_package.nil? || work_package.project.personal_workspace?
        head :not_found
      else
        render json: todos_json(work_package)
      end
    end

    def show
      render(TextTodoPanelComponent.new(link: @link, user: current_user), layout: false)
    end

    def update
      call = params.key?(:done) ? complete : plan
      call.success? ? refresh_after_update : render_error_flash_message_via_turbo_stream(message: call.message)

      respond_with_turbo_streams(status: call)
    end

    def comment
      call = AddWorkPackageNoteService.new(user: current_user, work_package: @link.task).call(params[:message].to_s.strip)

      if call.success?
        replace_via_turbo_stream(component: TextTodoMessagesComponent.new(task: @link.task, focus: true))
        dispatch_event_via_turbo_stream(CHANGED_EVENT)
      else
        render_error_flash_message_via_turbo_stream(message: call.message)
      end

      respond_with_turbo_streams(status: call)
    end

    private

    def find_link
      task = planner_project.work_packages.find_by_display_id(params[:id])
      @link = TaskLink.where(user: current_user).where.associated(:text_anchor).find_by(task:) if task

      render_404 unless @link && WorkPackage.visible(current_user).exists?(@link.work_package_id)
    end

    def complete
      CompleteTaskService
        .new(user: current_user, work_package: @link.task)
        .call(done: ActiveModel::Type::Boolean.new.cast(params[:done]))
    end

    def plan
      attributes = params.expect(task: %i[date day_part])
      date = attributes[:date].presence

      WorkPackages::UpdateService
        .new(user: current_user, model: @link.task)
        .call(start_date: date, due_date: date, **DayPartField.find.attributes_for(attributes[:day_part].presence_in(day_parts)))
    end

    def day_parts = DayPartField::DAY_PARTS.map(&:to_s)

    def refresh_after_update
      @link.reload
      replace_via_turbo_stream(component: TextTodoDetailsComponent.new(link: @link))
      replace_via_turbo_stream(component: PrivateTodosComponent.new(work_package: @link.work_package, user: current_user))
      dispatch_event_via_turbo_stream(CHANGED_EVENT)
    end

    def todos_json(work_package)
      tasks = TaskLink.private_tasks(user: current_user, work_package:).includes(:status, :author).to_a
      anchors = TextAnchor.by_task_id(user: current_user, tasks:)

      tasks.filter_map { |task| anchors[task.id]&.then { todo_json(task, it) } }
    end

    def todo_json(task, anchor)
      messages = TextTodoMessagesComponent.messages_of(task)

      {
        id: task.id,
        subject: task.subject,
        done: task.closed?,
        url: planner_text_todo_path(task),
        preview: render_to_string(TextTodoPreviewComponent.new(task:, messages:), layout: false),
        **anchor.slice(:place, :quote, :prefix, :suffix, :position).symbolize_keys,
        journalId: anchor.journal_id
      }
    end
  end
end
