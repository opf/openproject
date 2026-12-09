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

class FillDeployTargetsFromGithub < ActiveRecord::Migration[8.1]
  # The old deploy status job only ever checked pull requests of this repository
  REPOSITORY = "opf/openproject"
  # The old job always reached its targets via HTTPS
  OLD_TARGET_URL = "'https://' || deploy_targets.host"

  def up
    return unless table_exists?(:deploy_targets)

    provider_id = select_value(<<~SQL.squish)
      SELECT MIN(id) FROM repository_providers WHERE type = 'Repositories::GithubProvider'
    SQL
    return if provider_id.nil?

    ActiveRecord::Base.transaction do
      insert_deploy_targets(provider_id)
      insert_deployed_status_checks(provider_id)
      insert_pending_status_checks(provider_id)
    end
  end

  def down
    execute("DELETE FROM repository_deploy_targets")
  end

  private

  def insert_deploy_targets(provider_id)
    execute(<<~SQL.squish)
      INSERT INTO repository_deploy_targets(provider_id, type, repository, name, url, options, created_at, updated_at)
      SELECT #{provider_id}, type, #{quote(REPOSITORY)}, host, #{OLD_TARGET_URL}, options, created_at, updated_at
      FROM deploy_targets
      ON CONFLICT (provider_id, repository, url) DO NOTHING
    SQL
  end

  # The old job marked a pull request as deployed once the first target contained it and never checked
  # it again for any target. Marking it as deployed for all targets keeps it from being commented again.
  def insert_deployed_status_checks(provider_id)
    execute(<<~SQL.squish)
      INSERT INTO repository_deploy_status_checks(deploy_target_id, merge_request_id, deployed_at, created_at, updated_at)
      SELECT repository_deploy_targets.id, repository_merge_requests.id, github_pull_requests.updated_at, NOW(), NOW()
      FROM github_pull_requests
      JOIN repository_merge_requests ON repository_merge_requests.web_url = github_pull_requests.github_html_url
                                    AND repository_merge_requests.provider_id = #{provider_id}
      CROSS JOIN repository_deploy_targets
      WHERE github_pull_requests.state = 'deployed'
        AND repository_deploy_targets.provider_id = #{provider_id}
    SQL
  end

  def insert_pending_status_checks(provider_id)
    execute(<<~SQL.squish)
      INSERT INTO repository_deploy_status_checks(deploy_target_id, merge_request_id, core_sha, created_at, updated_at)
      SELECT repository_deploy_targets.id, repository_merge_requests.id, deploy_status_checks.core_sha,
             deploy_status_checks.created_at, deploy_status_checks.updated_at
      FROM deploy_status_checks
      JOIN deploy_targets ON deploy_targets.id = deploy_status_checks.deploy_target_id
      JOIN repository_deploy_targets ON repository_deploy_targets.url = #{OLD_TARGET_URL}
                                    AND repository_deploy_targets.provider_id = #{provider_id}
                                    AND repository_deploy_targets.repository = #{quote(REPOSITORY)}
      JOIN github_pull_requests ON github_pull_requests.id = deploy_status_checks.github_pull_request_id
      JOIN repository_merge_requests ON repository_merge_requests.web_url = github_pull_requests.github_html_url
                                    AND repository_merge_requests.provider_id = #{provider_id}
      ON CONFLICT (deploy_target_id, merge_request_id) DO NOTHING
    SQL
  end
end
