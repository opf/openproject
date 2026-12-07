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

require "open_project/plugins"

module OpenProject::GithubIntegration
  class Engine < ::Rails::Engine
    engine_name :openproject_github_integration

    include OpenProject::Plugins::ActsAsOpEngine

    # TODO: webhook_secret should be marked as `secret: true`, but that is only supported
    # for string settings, not for keys inside this plugin settings hash.
    def self.settings
      {
        default: {
          "github_user_id" => nil,
          "webhook_secret" => nil
        }
      }
    end

    initializer "github.feature_decisions" do
      OpenProject::FeatureDecisions.add :deploy_targets
    end

    register(
      "openproject-github_integration",
      author_url: "https://www.openproject.org/",
      bundled: true,
      settings:
    ) do
      ::Redmine::MenuManager.map(:admin_menu) do |menu|
        menu.push :admin_github_integration,
                  { controller: "/github_integration/admin/settings", action: "show" },
                  parent: :admin_integrations,
                  if: ->(_) { User.current.admin? },
                  caption: "GitHub",
                  icon: "mark-github"
      end

      project_module(:github, dependencies: :work_package_tracking) do
        permission(:show_github_content,
                   {},
                   permissible_on: %i[work_package project])
      end
    end

    add_cron_jobs do
      jobs = {}

      # Enabling the feature flag at runtime won't enable
      # the cron job. So if you want this feature, enable it
      # at start-time.
      if OpenProject::FeatureDecisions.deploy_targets_active?
        jobs[:"Cron::CheckDeployStatusJob"] = {
          cron: "15,45 * * * *", # runs every half hour
          class: ::Cron::CheckDeployStatusJob.name
        }
      end

      jobs
    end
  end
end
