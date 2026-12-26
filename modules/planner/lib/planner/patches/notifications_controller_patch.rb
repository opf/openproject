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

module Planner::Patches::NotificationsControllerPatch
  extend ActiveSupport::Concern

  included do
    before_action :show_discussion_at_its_text, only: :split_view
  end

  private

  # Notifications are listed by work package, so the latest one decides what is shown of it.
  def show_discussion_at_its_text
    return if params[:planner_discussion] || params[:tab] != "activity"

    discussion = unread_discussion
    return unless discussion

    redirect_to details_notifications_path(request.query_parameters.symbolize_keys.merge(discussion.location))
  end

  def unread_discussion
    work_package = WorkPackage.visible(current_user).find_by_display_id(params[:work_package_id].to_s)
    return unless work_package

    notification = Notification.where(recipient: current_user, resource: work_package, read_ian: false).order(:id).last
    discussion = notification&.planner_message&.discussion

    discussion if discussion&.visible?(current_user)
  end
end
