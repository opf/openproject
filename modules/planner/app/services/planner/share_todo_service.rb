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
  class ShareTodoService < Shares::CreateService
    def initialize(user:)
      super(user:, contract_class: ShareTodoContract)
    end

    def call(task:, recipient:)
      super(entity: task, user_id: recipient.id, role_ids: [commenter_role_id])
        .on_success { [user, recipient].each { task.add_watcher(it) } }
    end

    private

    def attributes_service_class = Shares::SetAttributesService

    def commenter_role_id = WorkPackageRole.where(builtin: Role::BUILTIN_WORK_PACKAGE_COMMENTER).pick(:id)

    # Recipients are notified of the message mentioning them.
    def send_notification(_share) = nil
  end
end
