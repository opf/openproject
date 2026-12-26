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

require "open_project/plugins"

module Planner
  class Engine < ::Rails::Engine
    engine_name :openproject_planner

    include OpenProject::Plugins::ActsAsOpEngine

    register "planner",
             author_url: "https://www.openproject.org",
             bundled: true,
             settings: { default: { "role_id" => nil } } do
      visible = ->(*) { User.current.logged? && OpenProject::FeatureDecisions.planner_active? }

      menu :personal_menu,
           :planner,
           { controller: "/planner/views", action: "show", view: "open" },
           after: :my_page,
           caption: :"planner.title",
           icon: "check-circle",
           if: visible

      menu :personal_menu,
           :planner_views,
           { controller: "/planner/views", action: "show", view: "open" },
           parent: :planner,
           partial: "planner/menus/menu",
           if: visible

      menu :work_package_split_view,
           :todos,
           { tab: :todos },
           skip_permissions_check: true,
           after: :activity,
           if: ->(project) { visible.call && !project&.personal_workspace? },
           badge: ->(work_package:, **) { Planner::TaskLink.open_count(user: User.current, work_package:) },
           caption: :"js.work_packages.tabs.todos"

      menu :account_menu,
           :planner,
           { controller: "/planner/views", action: "show", view: "open" },
           after: :my_page,
           caption: :"planner.title",
           icon: "check-circle",
           if: visible

      {
        boards: "op-boards",
        meetings: "comment-discussion",
        documents: "note",
        wiki: "book"
      }.each do |name, icon|
        menu :account_menu,
             :"space_#{name}",
             { controller: "/planner/spaces", action: "show", module: name.to_s },
             before: :my_account,
             caption: :"planner.space.#{name}",
             icon:,
             if: visible
      end
    end

    initializer "planner.project_menu" do
      Rails.application.config.after_initialize do
        ::Redmine::MenuManager.map(:project_menu) do |menu|
          unless_personal = ->(project) { !project&.personal_workspace? }

          todos_instead = ->(project) { project&.personal_workspace? && OpenProject::FeatureDecisions.planner_active? }

          menu.push :planner,
                    { controller: "/planner/views", action: "show", view: "open", project_id: nil },
                    before: :work_packages,
                    caption: :"planner.title",
                    icon: "check-circle",
                    if: todos_instead

          menu.add_condition(:overview, unless_personal)
          menu.add_condition(:work_packages, ->(project) { !todos_instead.call(project) })
          menu.add_condition(:work_packages_query_select, ->(project) { !todos_instead.call(project) })
          menu.add_condition(:settings, unless_personal)
          menu.add_condition(:settings_project_wiki, unless_personal)
        end
      end
    end

    initializer "planner.feature_decisions" do
      OpenProject::FeatureDecisions.add :planner,
                                        description: "My space: a personal workspace with private to-dos."
    end

    initializer "planner.permissions" do
      Rails.application.reloader.to_prepare do
        OpenProject::AccessControl.permission(:view_work_packages)
          .controller_actions
          .push(
            "planner/views/show",
            "planner/menus/show",
            "planner/spaces/show",
            "planner/text_todos/show"
          )

        OpenProject::AccessControl.permission(:edit_work_packages)
          .controller_actions
          .push(
            "planner/tasks/new_dialog",
            "planner/tasks/create",
            "planner/tasks/update",
            "planner/tasks/move",
            "planner/tasks/drop",
            "planner/tasks/defer",
            "planner/tasks/defer_dialog",
            "planner/tasks/edit_dialog",
            "planner/tasks/details",
            "planner/text_todos/create",
            "planner/text_todos/update"
          )

        OpenProject::AccessControl.permission(:delete_work_packages)
          .controller_actions
          .push(
            "planner/tasks/destroy"
          )
      end
    end

    patches %i[Project User WorkPackage Notification Member Capability ProjectType Role RolePermission]
    patches %i[Type TypeVariant Workflow]
    patches %i[FormConfiguration FormConfigurationGroup FormConfigurationAttribute]
    patch_with_namespace :Workflows, :StatusTransition
    patch_with_namespace :WorkPackages, :BaseContract
    patch_with_namespace :WorkPackages, :CreateNoteContract
    patch_with_namespace :Reminders, :ScheduleReminderJob
    patch_with_namespace :Header, :ProjectsController
    patch_with_namespace :Projects, :UnarchiveContract
    patch_with_namespace :Projects, :DeleteContract
    patches %i[BoardsHelper NotificationsController WorkPackagesController]
    patch_with_namespace :Boards, :BoardsController
    patch_with_namespace :Webhooks, :Webhook
    patch_with_namespace :Overviews, :OverviewsController
    patch_with_namespace :Wikis, :ProjectSettings, :WikiController
    patch_with_namespace :Ldap, :BaseService

    patch_with_namespace :API, :V3, :Notifications, :PropertyFactory
    patch_with_namespace :Users, :ReplaceMentionsService

    replace_principal_references "Planner::Discussion" => %i[user_id], "Planner::Message" => %i[user_id]

    config.to_prepare do
      Planner::Hooks
    end

    initializer "planner.event_subscriptions" do
      Rails.application.config.after_initialize do
        OpenProject::Notifications.subscribe(OpenProject::Events::MEMBER_DESTROYED) do |payload|
          Planner::OrphanedProjectService.new(payload[:member]).call
        end
      end
    end
  end
end
