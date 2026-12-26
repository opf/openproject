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
  # A personal workspace cannot be archived by hand; it is archived while its user is locked and
  # restored once they are active again.
  class SyncWorkspaceStatusService
    def initialize(user)
      @user = user
    end

    def call
      return ServiceResult.success unless workspace

      if user.locked? && workspace.active?
        change_with(::Projects::ArchiveService)
      elsif user.active? && workspace.archived?
        change_with(::Projects::UnarchiveService)
      else
        ServiceResult.success(result: workspace)
      end
    end

    private

    attr_reader :user

    def workspace
      return @workspace if defined?(@workspace)

      project = Project.find_by(id: user.pref.planner_project_id)
      @workspace = (project if project&.personal_workspace?)
    end

    def change_with(service)
      service.new(user: User.system, model: workspace, contract_class: EmptyContract).call
    end
  end
end
