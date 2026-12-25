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
    MAX_MENTIONABLES = 8
    UNDO_KEY = "planner-text-todo-undo"

    # Those a to-do is shared with do not need a space of their own, nor does looking at a work package.
    skip_before_action :require_planner_project, :authorize_in_planner

    authorization_checked! :index, :mentionables, :show, :update, :comment, :unshare

    before_action :find_link, only: %i[show update comment unshare]
    before_action :require_owner, only: :unshare

    def index
      work_package = WorkPackage.visible(current_user).find_by_display_id(params[:work_package_id].to_s)

      if work_package.nil? || work_package.project.personal_workspace?
        head :not_found
      else
        render json: todos_json(work_package)
      end
    end

    # The people a message can mention: of an existing to-do, or of one about to be created.
    def mentionables
      users = mentionable_users
      return if performed?

      people = users.like(params[:query].to_s).ordered_by_name.limit(MAX_MENTIONABLES)
      render json: people.map { { id: it.id, name: it.name } }
    end

    def show
      render(TextTodoPanelComponent.new(link: @link, user: current_user), layout: false)
    end

    def update
      # Whoever edits the text keeps the to-do at its place, but only the owner changes the to-do itself.
      return if !following_text? && !require_owner

      call = update_todo
      call.success? ? refresh_after_update : render_error_flash_message_via_turbo_stream(message: call.message)

      respond_with_turbo_streams(status: call)
    end

    def comment
      call = PostMessageService.new(user: current_user, link: @link).call(params[:message])

      if call.success?
        replace_via_turbo_stream(component: TextTodoMessagesComponent.new(link: @link, focus: true))
        refresh_details
        dispatch_event_via_turbo_stream(CHANGED_EVENT)
      else
        render_error_flash_message_via_turbo_stream(message: call.message)
      end

      respond_with_turbo_streams(status: call)
    end

    def unshare
      share = Sharing.new(@link).shares.find_by!(user_id: params.expect(:user_id))
      Shares::DeleteService.new(user: current_user, model: share, contract_class: EmptyContract).call
      refresh_details
      dispatch_event_via_turbo_stream(CHANGED_EVENT)

      respond_with_turbo_streams
    end

    private

    def find_link
      task = WorkPackage.visible(current_user).find_by_display_id(params[:id].to_s)
      @link = TaskLink.accessible_to(current_user).where.associated(:text_anchor).find_by(task:) if task
      return @link if @link && WorkPackage.visible(current_user).exists?(@link.work_package_id)

      render_404
    end

    def require_owner
      return true if @link.user == current_user

      render_403
      false
    end

    def mentionable_users
      return candidates unless params.key?(:id)

      find_link && Sharing.new(@link).mentionable_by(current_user)
    end

    def candidates
      work_package = WorkPackage.visible(current_user).find_by_display_id(params[:work_package_id].to_s)

      work_package ? Sharing.candidates(work_package:, user: current_user) : User.none
    end

    def following_text? = params.dig(:task, :text_anchor).present?

    def update_todo
      return complete if params.key?(:done)

      following_text? ? follow_text : plan
    end

    def follow_text
      attributes = params.expect(task: [{ text_anchor: %i[quote prefix suffix position] }])[:text_anchor]
      followed = @link.text_anchor.follow(attributes)

      ServiceResult.new(success: followed, result: @link.task, message: (t("planner.errors.text_not_found") unless followed))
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
      update_undo_flash if params.key?(:done)
      refresh_details
      dispatch_event_via_turbo_stream(CHANGED_EVENT)
    end

    def refresh_details
      replace_via_turbo_stream(component: TextTodoDetailsComponent.new(link: @link, user: current_user))
      replace_via_turbo_stream(component: PrivateTodosComponent.new(work_package: @link.work_package, user: current_user))
    end

    def update_undo_flash
      turbo_streams << turbo_stream.remove_all("[data-unique-key='#{UNDO_KEY}']")
      return unless @link.task.closed?

      turbo_streams << undo_flash.render_as_turbo_stream(view_context:, action: :flash)
    end

    def undo_flash
      flash = OpPrimer::FlashComponent.new(scheme: :success, unique_key: UNDO_KEY).with_content(t("planner.text_todo.done"))
      flash.with_action_button(tag: :a, href: planner_text_todo_path(@link.task, done: false),
                               data: { turbo_method: :patch, turbo_stream: true }) { t("planner.text_todo.undo") }
      flash
    end

    def todos_json(work_package)
      TaskLink
        .accessible_to(current_user)
        .where(work_package:)
        .where.associated(:text_anchor)
        .includes(:user, text_anchor: :journal, task: %i[status author])
        .order(:id)
        .map { todo_json(it) }
    end

    def todo_json(link)
      task = link.task

      {
        id: task.id,
        subject: task.subject,
        done: task.closed?,
        url: planner_text_todo_path(task),
        avatar: render_to_string(TextTodoAvatarComponent.new(user: link.user), layout: false),
        preview: render_to_string(TextTodoPreviewComponent.new(link:), layout: false),
        **link.text_anchor.slice(:place, :quote, :prefix, :suffix, :position).symbolize_keys,
        journalId: link.text_anchor.journal_id
      }
    end
  end
end
