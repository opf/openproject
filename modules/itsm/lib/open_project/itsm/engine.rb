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

# Prevent load-order problems in case openproject-plugins is listed after a plugin in the Gemfile
# or not at all
require "open_project/plugins"

module OpenProject::ITSM
  class Engine < ::Rails::Engine
    engine_name :openproject_itsm

    include OpenProject::Plugins::ActsAsOpEngine

    initializer "openproject_itsm.inflections" do
      ActiveSupport::Inflector.inflections(:en) do |inflect|
        inflect.acronym "ITSM"
      end
    end

    class_inflection_override("itsm" => "ITSM")

    initializer "openproject_itsm.feature_decisions" do
      OpenProject::FeatureDecisions.add :helpdesk,
                                        description: "Enables help desk features (incoming email mailboxes per project)."
      OpenProject::FeatureDecisions.add :service_portal,
                                        description: "Enables the service portal and its administration."
    end

    initializer "openproject_itsm.configuration" do
      ::Settings::Definition.add :helpdesk_enabled,
                                 description: "Enables/disables help desk functionality.",
                                 writable: true,
                                 default: false,
                                 format: :boolean
      ::Settings::Definition.add :service_portal_information,
                                 description: "Information shown above the request forms in the service portal.",
                                 writable: true,
                                 default: ""
    end

    register "openproject-itsm", author_url: "https://www.openproject.org", bundled: true do
      project_module :helpdesk, if: -> { OpenProject::FeatureDecisions.helpdesk_active? } do
        permission :manage_helpdesk,
                   {
                     "itsm/project_settings/helpdesk": %i[show create_incoming_mailbox create_outgoing_mailbox]
                   },
                   permissible_on: :project,
                   require: :member
      end

      menu :global_menu,
           :service_portal,
           { controller: "/itsm/service_portal", action: :show },
           caption: :"itsm.service_portal.title",
           after: :home,
           icon: :"op-life-ring",
           if: ->(*) { OpenProject::FeatureDecisions.service_portal_active? }

      menu :admin_menu,
           :admin_service_portal,
           { controller: "/itsm/admin/service_portal", action: :show },
           caption: :"itsm.service_portal.title",
           after: :helpdesk,
           icon: :"op-life-ring",
           if: ->(*) { OpenProject::FeatureDecisions.service_portal_active? && User.current.admin? }

      menu :admin_menu,
           :helpdesk,
           { controller: "/itsm/admin/settings", action: "show" },
           caption: :label_helpdesk,
           after: :api_and_webhooks,
           icon: :"op-life-ring",
           if: ->(_) { User.current.admin? && OpenProject::FeatureDecisions.helpdesk_active? }

      menu :project_menu,
           :settings_helpdesk,
           { controller: "/itsm/project_settings/helpdesk", action: "show" },
           caption: :label_helpdesk,
           parent: :settings,
           after: :settings_project_storages,
           if: ->(project) { project.module_enabled?("helpdesk") && OpenProject::FeatureDecisions.helpdesk_active? }
    end

    include_module "Projects::HelpdeskMailboxes", into: "Project"

    add_cron_jobs do
      {
        "ITSM::Mailboxes::ScheduleFetchesJob": {
          cron: "*/15 * * * *",
          class: ::ITSM::Mailboxes::ScheduleFetchesJob.name
        }
      }
    end

    initializer "openproject_itsm.event_subscriptions" do
      Rails.application.config.after_initialize do
        OpenProject::Notifications.subscribe(OpenProject::Events::MODULE_ENABLED) do |payload|
          enabled_module = payload[:enabled_module]
          next unless enabled_module.name == "helpdesk" && enabled_module.project

          ITSM::HelpdeskUsers::AddToProjectService.new(project: enabled_module.project).call.on_failure do |result|
            OpenProject.logger.error("Help desk user not added to project #{enabled_module.project.id}: #{result.message}")
          end
        end
      end
    end
  end
end
