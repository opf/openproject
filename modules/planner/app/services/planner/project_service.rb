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
  # The user's private "My space" project, created on first use. Its id is kept in the user's
  # preferences; a project the user has left or that was archived is replaced by a new one.
  class ProjectService
    MODULES = %w[work_package_tracking board_view meetings documents].freeze

    def initialize(user)
      @user = user
    end

    def call
      existing_project ? ServiceResult.success(result: up_to_date(existing_project)) : find_or_create_project
    end

    private

    attr_reader :user

    def find_or_create_project
      OpenProject::Mutex.with_advisory_lock(User, "planner_project_#{user.id}") do
        # Another request may have created the project while this one waited for the lock.
        user.pref.reload if user.pref.persisted?
        existing_project ? ServiceResult.success(result: existing_project) : create_project
      end
    end

    def existing_project
      @existing_project ||= Project
                              .active
                              .where(id: user.pref.planner_project_id)
                              .find { user.member_of?(it) }
    end

    def create_project
      SetupService.new.call
        .bind { |setup| create_private_project(setup.type).bind { add_member(it, setup.role) } }
        .on_success do |call|
          user.pref.update!(planner_project_id: call.result.id)
          user.reset_permission_caches
        end
    end

    def create_private_project(type)
      Projects::CreateService
        .new(user: User.system)
        .call(name: workspace_name, public: false, workspace_type: "project")
        .on_success do |call|
          enable_capabilities(call.result)
          call.result.update!(personal_workspace: true,
                              project_types: [ProjectType.new(type:)])
        end
    end

    # Nobody can rename a personal workspace, so it follows its owner's language.
    def workspace_name
      I18n.t("planner.project_name", locale: user.language.presence || Setting.default_language)
    end

    # Workspaces created before a capability was added receive it on the next visit.
    def up_to_date(project)
      return project if !project.personal_workspace? || capabilities_enabled?(project)

      enable_capabilities(project)
      SetupService.new.call.on_success { |call| use_built_in_type(project, call.result.type) }
      user.reset_permission_caches
      project
    end

    def capabilities_enabled?(project)
      project.name == workspace_name && project.enabled_module_names.to_set == MODULES.to_set &&
        project.wiki&.enabled? && project.project_types.pluck(:type_id) == [BuiltIn.type_id] &&
        SetupService.up_to_date?
    end

    def enable_capabilities(project)
      project.update!(name: workspace_name, enabled_module_names: MODULES)
      (project.wiki || project.build_wiki(start_page: "Wiki")).update!(enabled: true)
    end

    def use_built_in_type(project, type)
      project.update!(project_types: [ProjectType.new(type:)])
      project.work_packages.where.not(type:).update_all(type_id: type.id)
    end

    def add_member(project, role)
      Members::CreateService
        .new(user: User.system, contract_class: EmptyContract)
        .call(project:, principal: user, roles: [role], send_notifications: false)
        .map { project }
    end
  end
end
