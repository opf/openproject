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
  class TextTodosController < ApplicationController
    include OpTurbo::ComponentStream
    include Planner::RequestContext
    include WorkPackageTodosStreams

    authorization_checked! :show, :create, :update

    before_action :find_work_package, only: :create
    before_action :find_link, only: %i[show update]

    def show
      render(TodoPanelComponent.new(link: @link, user: current_user), layout: false)
    end

    def create
      attributes = params.expect(discussion: [:subject,
                                              { text_anchor: %i[place journal_id message_id quote prefix suffix position] }])

      respond_to_change(@work_package) do
        CreateTextTodoService
          .new(user: current_user, project: planner_project)
          .call(subject: attributes[:subject], work_package: @work_package,
                text_anchor: TextAnchor.for(@work_package, attributes[:text_anchor]))
      end
    end

    def update
      attributes = params.expect(discussion: [{ text_anchor: %i[quote prefix suffix position] }])[:text_anchor]

      respond_to_change(@link.work_package) do
        followed = @link.text_anchor.follow(attributes)
        ServiceResult.new(success: followed, message: (t("planner.errors.todo_text_not_found") unless followed))
      end
    end

    private

    def find_work_package
      @work_package = WorkPackage.visible(current_user).find_by_display_id(params[:work_package_id].to_s)
      render_404 if @work_package.nil? || @work_package.project.personal_workspace?
    end

    def find_link
      @link = TaskLink.with_visible_text(current_user).find_by(id: params[:id])
      render_404 unless @link
    end

    def respond_to_change(work_package)
      call = yield

      if call.success?
        update_work_package_todos_via_turbo_stream(work_package)
      else
        render_error_flash_message_via_turbo_stream(message: call.message)
      end

      respond_with_turbo_streams(status: call)
    end
  end
end
