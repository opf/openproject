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

module Planner::Patches::UserPatch
  extend ActiveSupport::Concern

  included do
    after_destroy :delete_abandoned_discussions
    after_update :sync_personal_workspace, if: :saved_change_to_status?
  end

  private

  # What the user has written now belongs to the deleted user. Nobody can see a restricted discussion anymore
  # that was not shared with anybody else.
  def delete_abandoned_discussions
    Planner::Discussion
      .where(user: DeletedUser.first, restricted: true)
      .where.missing(:participations)
      .destroy_all
  end

  def sync_personal_workspace
    Planner::SyncWorkspaceStatusService.new(self).call
  end
end
