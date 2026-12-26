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
  class TasksController < ApplicationController
    include OpTurbo::ComponentStream
    include Planner::RequestContext
    include WorkPackageTodosStreams
    include UndoableCompletion

    authorization_checked! :new_dialog, :create, :update, :destroy, :move, :drop, :defer, :defer_dialog

    before_action :find_task, only: %i[update destroy move drop defer defer_dialog]

    def new_dialog
      work_package = find_visible_work_package(params[:work_package_id]) if params.key?(:work_package_id)
      return render_404 if params.key?(:work_package_id) && !work_package

      respond_with_dialog add_todo_dialog(work_package)
    end

    def create
      call = task_params[:work_package_id].present? ? add_todo_about_work_package : create_todo
      if call.success?
        close_dialog_via_turbo_stream(Planner::AddTodoDialogComponent::DIALOG_ID)
        render_success_flash_message_via_turbo_stream(message: call.message) if call.message
      end

      respond_with_view(call)
    end

    def update
      call = Planner::CompleteTaskService
               .new(user: current_user, work_package: @task)
               .call(done: ActiveModel::Type::Boolean.new.cast(params[:done]))
      update_undo_flash if call.success? && !on_work_package?

      respond_with_view(call)
    end

    def destroy
      call = WorkPackages::DeleteService.new(user: current_user, model: @task).call

      respond_with_view(call)
    end

    def move
      respond_with_view(Planner::PlaceTaskService.new(work_package: @task).call(to: params[:to]))
    end

    def drop
      below = planner_project.work_packages.find_by(id: params[:prev_id]) if params[:prev_id].present?

      respond_with_view(Planner::PlaceTaskService.new(work_package: @task).drop(to: params[:list_id], below:))
    end

    def defer_dialog
      date = @task.todo_placement&.deferred_until || current_user.today.tomorrow
      respond_with_dialog DeferDialogComponent.new(task: @task, view: current_view, date:)
    end

    def defer
      call = Planner::PlaceTaskService.new(work_package: @task).defer(date: params[:date].to_s.to_date, today: current_user.today)
      close_dialog_via_turbo_stream(DeferDialogComponent::DIALOG_ID) if call.success?
      respond_with_view(call)
    rescue Date::Error
      render_400
    end

    private

    def find_task
      @task = planner_project.work_packages.find_by_display_id(params[:id])

      render_404 unless @task
    end

    def task_params
      params.expect(task: %i[subject bucket description work_package_id message])
    end

    def text_anchor_params
      params.expect(task: [{ text_anchor: %i[place journal_id quote prefix suffix position] }])[:text_anchor]
    end

    def find_visible_work_package(id) = WorkPackage.visible(current_user).find_by_display_id(id.to_s)

    def add_todo_dialog(work_package)
      Planner::AddTodoDialogComponent.new(view: current_view, planner_project:, work_package:)
    end

    def create_todo
      Planner::CreateTaskService
        .new(user: current_user, project: planner_project)
        .call(subject: task_params[:subject], description: task_params[:description],
              bucket: task_params[:bucket].presence_in(Placement::BUCKETS))
    end

    def add_todo_about_work_package
      work_package = find_visible_work_package(task_params[:work_package_id])
      return ServiceResult.failure(message: t("planner.errors.work_package_not_found")) unless work_package

      text_anchor = TextAnchor.for(work_package, text_anchor_params) if params[:task].key?(:text_anchor)
      return ServiceResult.failure(message: t("planner.errors.text_not_found")) if text_anchor&.invalid?

      text_anchor ? add_with_message(work_package:, text_anchor:) : add_work_package(work_package:)
    end

    def add_work_package(**)
      Planner::AddWorkPackageService
        .new(user: current_user, project: planner_project)
        .call(note: todo_title, description: task_params[:description], **)
    end

    def todo_title = task_params[:subject].presence || MessageTitle.for(task_params[:message])

    # Nothing is created if the message can't be shared with those it mentions.
    def add_with_message(**)
      call = nil

      ApplicationRecord.transaction do
        call = add_work_package(**)
        message = add_message(call.result) if call.success? && task_params[:message].present?
        call = message if message&.failure?
        raise ActiveRecord::Rollback if call.failure?
      end

      call
    end

    def add_message(task)
      Planner::PostMessageService.new(user: current_user, link: TaskLink.find_by!(task:)).call(task_params[:message])
    end

    def respond_with_view(call)
      if call.success?
        on_work_package? ? refresh_work_package_todos : refresh_view_via_turbo_stream
      else
        render_error_flash_message_via_turbo_stream(message: call.message)
      end

      respond_with_turbo_streams(status: call) do |format|
        format.html do
          flash[:error] = call.message if call.failure?
          redirect_to current_view.path, status: :see_other
        end
      end
    end

    def on_work_package? = params.key?(:from_work_package)

    def update_undo_flash
      undo_path = planner_task_path(@task, done: false, view: current_view.param)
      update_undo_flash_via_turbo_stream(@task, undo_path:)
    end

    def refresh_view_via_turbo_stream
      component = current_view.build_component(user: current_user, project: planner_project, adding: params[:adding])
      replace_via_turbo_stream(component:, method: :morph)
    end

    def refresh_work_package_todos
      work_package = find_visible_work_package(params[:from_work_package])

      update_work_package_todos_via_turbo_stream(work_package) if work_package
    end
  end
end
