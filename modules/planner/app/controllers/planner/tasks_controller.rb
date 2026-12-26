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
    include Undoable

    authorization_checked! :new_dialog, :create, :update, :destroy, :move, :drop, :defer, :defer_dialog,
                           :edit_dialog, :details

    before_action :find_task, only: %i[update destroy move drop defer defer_dialog edit_dialog details]

    def new_dialog
      work_package = find_visible_work_package(params[:work_package_id]) if params.key?(:work_package_id)
      return render_404 if params.key?(:work_package_id) && !work_package

      respond_with_dialog add_todo_dialog(work_package)
    end

    def create
      call = create_with_reminder
      if call.success?
        close_dialog_via_turbo_stream(Planner::AddTodoDialogComponent::DIALOG_ID)
        render_success_flash_message_via_turbo_stream(message: call.message) if call.message
      end

      respond_with_view(call)
    end

    def edit_dialog
      respond_with_dialog EditTodoDialogComponent.new(task: @task, user: current_user, view: current_view,
                                                      from_work_package: params[:from_work_package])
    end

    def details
      call = EditTaskService.new(user: current_user, task: @task).call(**details_params)
      close_dialog_via_turbo_stream(EditTodoDialogComponent::DIALOG_ID) if call.success?

      respond_with_view(call)
    end

    def update
      call = Planner::CompleteTaskService
               .new(user: current_user, work_package: @task)
               .call(done: ActiveModel::Type::Boolean.new.cast(params[:done]))

      if params[:in_dialog].present?
        refresh_status_in_dialog
      elsif call.success?
        update_undo_flash
      end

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
      call = Planner::PlaceTaskService.new(work_package: @task).defer(date: params[:date].to_s.to_date)
      close_dialog_via_turbo_stream(DeferDialogComponent::DIALOG_ID) if call.success?
      respond_with_view(call)
    rescue Date::Error
      render_400
    end

    private

    def refresh_status_in_dialog
      component = TodoStatusComponent.new(task: @task.reload, view: current_view, from_work_package: params[:from_work_package])
      replace_via_turbo_stream(component:)
    end

    def find_task
      @task = planner_project.work_packages.find_by_display_id(params[:id])

      render_404 unless @task
    end

    def task_params
      params.expect(task: %i[subject bucket description work_package_id due_date remind_at_date remind_at_time])
    end

    def details_params
      names = %i[subject description due_date remind_at_date remind_at_time]
      params.expect(task: names).to_h.symbolize_keys.reverse_merge(names.index_with { "" })
    end

    def find_visible_work_package(id) = WorkPackage.visible(current_user).find_by_display_id(id.to_s)

    def add_todo_dialog(work_package)
      Planner::AddTodoDialogComponent.new(view: current_view, planner_project:, work_package:,
                                          bucket: params.fetch(:bucket, nil).presence_in(Placement::BUCKETS))
    end

    def create_with_reminder
      call = nil

      ApplicationRecord.transaction do
        call = task_params[:work_package_id].present? ? add_todo_about_work_package : create_todo
        call = remind_about(call) if call.success? && call.result
        raise ActiveRecord::Rollback if call.failure?
      end

      call
    end

    def remind_about(creation)
      reminding = RemindService
                    .new(user: current_user, task: creation.result)
                    .call(date: task_params[:remind_at_date], time: task_params[:remind_at_time])

      reminding.success? ? creation : reminding
    end

    def create_todo
      Planner::CreateTaskService
        .new(user: current_user, project: planner_project)
        .call(subject: task_params[:subject], description: task_params[:description],
              due_date: task_params[:due_date], bucket: chosen_bucket)
    end

    def add_todo_about_work_package
      work_package = find_visible_work_package(task_params[:work_package_id])
      return ServiceResult.failure(message: t("planner.errors.work_package_not_found")) unless work_package

      Planner::AddWorkPackageService
        .new(user: current_user, project: planner_project)
        .call(work_package:, note: task_params[:subject], description: task_params[:description],
              due_date: task_params[:due_date], bucket: chosen_bucket)
    end

    def chosen_bucket = task_params[:bucket].presence_in(Placement::BUCKETS)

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
      update_undo_flash_via_turbo_stream(done: @task.closed?, message: t("planner.done"),
                                         undo_path: undo_path)
    end

    def undo_path
      planner_task_path(@task, done: false, view: current_view.param, from_work_package: params[:from_work_package])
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
