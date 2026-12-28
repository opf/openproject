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
# along with this program. If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

class WorkPackageWatchersController < ApplicationController
  include OpTurbo::ComponentStream
  include WorkPackageWatchersTab::UpdateResponses

  before_action :set_work_package
  before_action :authorize

  def new
    respond_with_dialog(WorkPackageWatchersTab::AddWatcherDialogComponent.new(work_package: @work_package))
  end

  def create
    user_ids = Array(params[:user_ids]).compact_blank
    user_ids = [nil] if user_ids.empty?

    users_by_id = User.visible.where(id: user_ids.compact).index_by(&:id)

    failures = []
    user_ids.each do |user_id|
      user = user_id.present? ? users_by_id[user_id.to_i] : nil
      Services::CreateWatcher.new(@work_package, user).run(
        failure: ->(watcher) { failures << failure_message(user, watcher) }
      )
    end

    respond_with_watchers_tab_update(
      message: I18n.t("js.label_watcher_added_successfully"),
      form_errors: failures.presence
    )
  end

  def destroy
    user = User.visible.find_by(id: params[:id])
    Services::RemoveWatcher.new(@work_package, user).run if user

    respond_with_watchers_tab_update(message: I18n.t("js.label_watcher_deleted_successfully"))
  end

  private

  def set_work_package
    @work_package = WorkPackage.visible.find(params.expect(:work_package_id))
  end

  def failure_message(user, watcher)
    message = watcher.errors.full_messages.to_sentence
    user ? "#{user.name}: #{message}" : message
  end
end
