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

module Planner::Patches::WorkPackagesControllerPatch
  extend ActiveSupport::Concern

  included do
    before_action :show_shared_todo_at_its_text, only: :show, if: -> { request.format.html? }
  end

  private

  # Only the owner has a use for the page of the to-do itself.
  def show_shared_todo_at_its_text
    link = Planner::TextAnchor.link_to_show(params[:id], user: current_user)
    return if link.nil? || link.user == current_user

    redirect_to work_package_path(link.work_package, "activity", planner_todo: link.task_id)
  end
end
