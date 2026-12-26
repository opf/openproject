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
  # The discussions about a work package's texts, shown right where the text is.
  class DiscussionsController < ApplicationController
    include OpTurbo::ComponentStream
    include WorkPackageTodosStreams
    include Undoable

    MAX_MENTIONABLES = 8

    before_action :require_login
    before_action :require_planner
    before_action :find_work_package, only: %i[index create]
    before_action :find_discussion, only: %i[show update destroy resolve comment pin unpin unshare]

    authorization_checked! :index, :mentionables, :show, :create, :update, :destroy, :resolve, :comment, :pin, :unpin, :unshare

    def index
      render json: {
        commentable: current_user.allowed_in_work_package?(:add_work_package_comments, @work_package),
        discussions: discussions_json + todos_json
      }
    end

    # The people a message can mention: in an existing discussion, or in one about to be started.
    def mentionables
      users = params.key?(:id) ? mentionables_in_existing : mentionables_in_new
      return if performed?

      people = users.like(params[:query].to_s).ordered_by_name.limit(MAX_MENTIONABLES)
      render json: people.map { { id: it.id, name: it.name } }
    end

    def show
      render(DiscussionPanelComponent.new(discussion: @discussion, user: current_user), layout: false)
    end

    def create
      attributes = params.expect(discussion: [:message, :restricted, :pin,
                                              { text_anchor: %i[place journal_id quote prefix suffix position] }])
      call = CreateDiscussionService
               .new(user: current_user, work_package: @work_package)
               .call(message: attributes[:message],
                     text_anchor: TextAnchor.for(@work_package, attributes[:text_anchor]),
                     restricted: boolean(attributes[:restricted]),
                     pin: boolean(attributes[:pin]))

      respond_to_change(call) { update_work_package_todos_via_turbo_stream(@work_package) }
    end

    # The text was edited, and the passage with it.
    def update
      attributes = params.expect(discussion: [{ text_anchor: %i[quote prefix suffix position] }])[:text_anchor]
      followed = @discussion.text_anchor.follow(attributes, trusted: @discussion.authored_by?(current_user))

      respond_to_change(ServiceResult.new(success: followed, message: (t("planner.errors.text_not_found") unless followed)))
    end

    def resolve
      return render_403 unless @discussion.resolvable_by?(current_user)

      @discussion.resolve(boolean(params[:done]))
      update_undo_flash_via_turbo_stream(done: @discussion.resolved?, message: t("planner.discussion.resolved"),
                                         undo_path: resolve_planner_discussion_path(@discussion, done: false))
      respond_to_change
    end

    def destroy
      return render_403 unless @discussion.deletable_by?(current_user)

      @discussion.destroy!
      respond_to_change(ServiceResult.success) { update_work_package_todos_via_turbo_stream(@discussion.work_package) }
    end

    def comment
      call = PostMessageService.new(user: current_user, discussion: @discussion).call(params[:message])

      respond_to_change(call) do
        @discussion.reload
        replace_via_turbo_stream(
          component: DiscussionMessagesComponent.new(discussion: @discussion, user: current_user, focus: true)
        )
        refresh_details
      end
    end

    def pin
      respond_to_change(PinDiscussionService.new(user: current_user, discussion: @discussion).call)
    end

    def unpin
      task = TaskLink.find_by!(user: current_user, discussion: @discussion).task

      respond_to_change(WorkPackages::DeleteService.new(user: current_user, model: task).call)
    end

    def unshare
      return render_403 unless @discussion.authored_by?(current_user)

      @discussion.participations.find_by!(user_id: params.expect(:user_id)).destroy!
      @discussion.reload
      respond_to_change
    end

    private

    def require_planner
      render_404 unless OpenProject::FeatureDecisions.planner_active?
    end

    def find_work_package
      @work_package = visible_work_package
      render_404 if @work_package.nil? || @work_package.project.personal_workspace?
    end

    def visible_work_package = WorkPackage.visible(current_user).find_by_display_id(params[:work_package_id].to_s)

    def find_discussion
      @discussion = Discussion.visible(current_user).find_by(id: params[:id])
      render_404 unless @discussion
    end

    def mentionables_in_existing
      find_discussion
      Mentionables.for_existing(@discussion, user: current_user) if @discussion
    end

    def mentionables_in_new
      work_package = visible_work_package
      return User.none unless work_package

      Mentionables.for_new(work_package:, user: current_user, restricted: boolean(params[:restricted]),
                           journal: work_package.journals.internal_visible.find_by(id: params[:journal_id]))
    end

    def respond_to_change(call = ServiceResult.success)
      if call.failure?
        render_error_flash_message_via_turbo_stream(message: call.message)
      elsif block_given?
        yield
      else
        refresh_details
      end

      respond_with_turbo_streams(status: call)
    end

    def refresh_details
      replace_via_turbo_stream(component: DiscussionDetailsComponent.new(discussion: @discussion, user: current_user))
      update_work_package_todos_via_turbo_stream(@discussion.work_package)
    end

    def boolean(value) = ActiveModel::Type::Boolean.new.cast(value).present?

    def discussions_json
      Discussion
        .visible(current_user)
        .where(work_package: @work_package)
        .includes(:user, :participants, :text_anchor, messages: :user)
        .order(:id)
        .map { discussion_json(it) }
    end

    def todos_json
      links = TaskLink
                .with_visible_text(current_user)
                .where(work_package: @work_package)
                .includes(:text_anchor, task: :status)
                .order(:id)

      links.map { todo_json(it) }
    end

    def todo_json(link)
      task = link.task
      reminder = task.reminders.upcoming_and_visible_to(current_user).last

      {
        kind: "todo",
        title: task.subject,
        restricted: false,
        resolved: task.closed?,
        url: planner_text_todo_path(link),
        avatar: helpers.render(todo_icon(task)),
        preview: render_to_string(TodoPreviewComponent.new(task:, user: current_user, reminder:), layout: false),
        **anchor_json(link.text_anchor)
      }
    end

    def todo_icon(task)
      Primer::Beta::Octicon.new(:"check-circle", color: Task.new(task, user: current_user).overdue? ? :danger : :accent)
    end

    def anchor_json(text_anchor)
      {
        id: text_anchor.key.to_s,
        **text_anchor.slice(:place, :quote, :prefix, :suffix, :position).symbolize_keys,
        journalId: text_anchor.journal_id
      }
    end

    def discussion_json(discussion)
      {
        kind: "thread",
        **discussion.slice(:title, :restricted).symbolize_keys,
        resolved: discussion.resolved?,
        url: planner_discussion_path(discussion),
        avatar: render_to_string(DiscussionAvatarComponent.new(user: discussion.user), layout: false),
        preview: render_to_string(DiscussionPreviewComponent.new(discussion:, user: current_user), layout: false),
        **anchor_json(discussion.text_anchor)
      }
    end
  end
end
