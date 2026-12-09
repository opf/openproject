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

class FillFromGithub < ActiveRecord::Migration[8.1]
  def up
    return unless table_exists?(:github_pull_requests)

    pr_url = select_value("SELECT github_html_url FROM github_pull_requests WHERE github_html_url != '' ORDER BY id DESC LIMIT 1")
    return if pr_url.blank?

    ActiveRecord::Base.transaction do
      provider_id = insert_provider(pr_url)

      insert_users(provider_id)
      insert_merge_requests(provider_id)
      insert_merge_request_work_packages(provider_id)
      insert_legacy_pipelines(provider_id)
      insert_pipeline_jobs(provider_id)
      update_legacy_pipeline_status(provider_id)
      insert_merge_request_pipelines(provider_id)
    end
  end

  def down
    # All other rows are deleted through cascading foreign keys
    execute("DELETE FROM repository_providers WHERE type = 'Repositories::GithubProvider'")
  end

  private

  def insert_provider(pr_url)
    base_url = URI.parse(pr_url).tap { |u| u.path = "" }
    # Read through Setting rather than the settings table so that ENV overrides are respected.
    # This requires the github_integration plugin to stay registered until this migration is squashed.
    options = provider_options(Setting.plugin_openproject_github_integration.stringify_keys, base_url)

    select_value(<<~SQL.squish)
      INSERT INTO repository_providers (name, type, options, created_at, updated_at)
      VALUES ('GitHub', 'Repositories::GithubProvider', #{quote(options.to_json)}, NOW(), NOW())
      RETURNING id
    SQL
  end

  def provider_options(settings, base_url)
    options = settings.except("github_user_id", "github_access_token").merge("url" => base_url)
    options["webhook_user_id"] = settings["github_user_id"] if settings.key?("github_user_id")
    options["api_token"] = settings["github_access_token"] if settings["github_access_token"].present?
    options
  end

  def insert_users(provider_id)
    execute(<<~SQL.squish)
      INSERT INTO repository_users(provider_id, external_id, name, username, avatar_url, created_at, updated_at)
      SELECT DISTINCT ON (github_id)
             #{provider_id}, github_id, github_login, github_login, github_avatar_url, created_at, updated_at
      FROM github_users
      ORDER BY github_id, updated_at DESC
    SQL
  end

  def insert_merge_requests(provider_id)
    # deployed is a status that the github_integration made up when using the deploy_targets feature flag
    # it's not a status that GitHub would normally return
    merged = "(github_pull_requests.state = 'deployed' OR github_pull_requests.merged)"

    execute(<<~SQL.squish)
      INSERT INTO repository_merge_requests(
        provider_id,
        repository_user_id,
        external_id,
        display_id,
        web_url,
        state,
        project_name,
        title,
        description,
        labels,
        external_updated_at,
        merge_commit_sha,
        merged_at,
        created_at,
        updated_at
      )
      SELECT
        #{provider_id},
        repository_users.id,
        github_pull_requests.github_id,
        github_pull_requests.number,
        github_pull_requests.github_html_url,
        CASE WHEN github_pull_requests.state = 'open' AND github_pull_requests.draft THEN 'draft'
             WHEN github_pull_requests.state = 'open' THEN 'opened'
             WHEN #{merged} THEN 'merged'
             ELSE 'closed' END,
        github_pull_requests.repository,
        COALESCE(github_pull_requests.title, ''),
        COALESCE(github_pull_requests.body, ''),
        CASE WHEN json_typeof(github_pull_requests.labels) = 'array' THEN
          COALESCE(
            (SELECT jsonb_agg(jsonb_build_object('title', label->>'name', 'color', '#' || (label->>'color')))
             FROM jsonb_array_elements(github_pull_requests.labels::jsonb) AS label),
            '[]'::jsonb
          )
        ELSE '[]'::jsonb END,
        COALESCE(github_pull_requests.github_updated_at, github_pull_requests.updated_at),
        CASE WHEN #{merged} THEN github_pull_requests.merge_commit_sha END,
        CASE WHEN #{merged} THEN github_pull_requests.merged_at END,
        github_pull_requests.created_at,
        github_pull_requests.updated_at
      FROM github_pull_requests
      LEFT OUTER JOIN github_users ON github_users.id = github_pull_requests.github_user_id
      LEFT OUTER JOIN repository_users ON repository_users.external_id = github_users.github_id::varchar
                                       AND repository_users.provider_id = #{provider_id}
      ON CONFLICT (provider_id, web_url) DO NOTHING
    SQL
  end

  def insert_merge_request_work_packages(provider_id)
    execute(<<~SQL.squish)
      INSERT INTO repository_merge_request_work_packages(merge_request_id, work_package_id, created_at, updated_at)
      SELECT repository_merge_requests.id, github_pull_requests_work_packages.work_package_id, NOW(), NOW()
      FROM github_pull_requests_work_packages
      JOIN github_pull_requests ON github_pull_requests.id = github_pull_requests_work_packages.github_pull_request_id
      JOIN repository_merge_requests ON repository_merge_requests.web_url = github_pull_requests.github_html_url
                                    AND repository_merge_requests.provider_id = #{provider_id}
      ON CONFLICT (work_package_id, merge_request_id) DO NOTHING
    SQL
  end

  # Check runs were stored without head SHA and repository ID, so they cannot be grouped into the
  # per-commit pipelines that the provider creates. Instead each pull request with check runs gets one
  # legacy pipeline holding the latest run of each check. It is never updated, newer pipelines supersede it.
  def insert_legacy_pipelines(provider_id)
    execute(<<~SQL.squish)
      INSERT INTO repository_pipelines(
        provider_id,
        external_id,
        external_project_id,
        status,
        web_url,
        started_at,
        completed_at,
        created_at,
        updated_at
      )
      SELECT
        #{provider_id},
        'legacy-' || github_pull_requests.id,
        github_pull_requests.repository,
        'created',
        github_pull_requests.github_html_url || '/checks',
        MIN(COALESCE(github_check_runs.started_at, github_check_runs.created_at)),
        CASE WHEN bool_and(github_check_runs.status = 'completed') THEN MAX(github_check_runs.completed_at) END,
        MIN(github_check_runs.created_at),
        MAX(github_check_runs.updated_at)
      FROM github_pull_requests
      JOIN (
        SELECT DISTINCT ON (github_pull_request_id, app_id, name) *
        FROM github_check_runs
        ORDER BY github_pull_request_id, app_id, name, COALESCE(started_at, created_at) DESC, id DESC
      ) github_check_runs ON github_check_runs.github_pull_request_id = github_pull_requests.id
      GROUP BY github_pull_requests.id
    SQL
  end

  def insert_pipeline_jobs(provider_id)
    execute(<<~SQL.squish)
      INSERT INTO repository_pipeline_jobs(
        pipeline_id,
        external_id,
        external_source_id,
        name,
        status,
        web_url,
        started_at,
        completed_at,
        created_at,
        updated_at
      )
      SELECT
        repository_pipelines.id,
        github_check_runs.github_id,
        github_check_runs.app_id,
        github_check_runs.name,
        CASE github_check_runs.status
          WHEN 'queued' THEN 'pending'
          WHEN 'in_progress' THEN 'running'
          WHEN 'completed' THEN
            CASE github_check_runs.conclusion
              WHEN 'failure' THEN 'failed'
              WHEN 'timed_out' THEN 'failed'
              WHEN 'cancelled' THEN 'canceled'
              WHEN 'stale' THEN 'canceled'
              WHEN 'skipped' THEN 'skipped'
              WHEN 'action_required' THEN 'manual'
              ELSE 'success'
            END
          ELSE 'pending'
        END,
        github_check_runs.github_html_url,
        COALESCE(github_check_runs.started_at, github_check_runs.created_at),
        github_check_runs.completed_at,
        github_check_runs.created_at,
        github_check_runs.updated_at
      FROM (
        SELECT DISTINCT ON (github_pull_request_id, app_id, name) *
        FROM github_check_runs
        ORDER BY github_pull_request_id, app_id, name, COALESCE(started_at, created_at) DESC, id DESC
      ) github_check_runs
      JOIN github_pull_requests ON github_pull_requests.id = github_check_runs.github_pull_request_id
      JOIN repository_pipelines ON repository_pipelines.external_id = 'legacy-' || github_pull_requests.id
                               AND repository_pipelines.provider_id = #{provider_id}
    SQL
  end

  def update_legacy_pipeline_status(provider_id)
    execute(<<~SQL.squish)
      UPDATE repository_pipelines
      SET status = pipeline_statuses.status
      FROM (
        SELECT pipeline_id,
               CASE
                 WHEN bool_or(status = 'failed') THEN 'failed'
                 WHEN bool_or(status = 'running') THEN 'running'
                 WHEN bool_or(status = 'pending') THEN 'pending'
                 WHEN bool_or(status = 'manual') THEN 'manual'
                 WHEN bool_or(status = 'canceled') THEN 'canceled'
                 WHEN bool_and(status = 'skipped') THEN 'skipped'
                 ELSE 'success'
               END AS status
        FROM repository_pipeline_jobs
        GROUP BY pipeline_id
      ) pipeline_statuses
      WHERE pipeline_statuses.pipeline_id = repository_pipelines.id
        AND repository_pipelines.provider_id = #{provider_id}
    SQL
  end

  def insert_merge_request_pipelines(provider_id)
    execute(<<~SQL.squish)
      INSERT INTO repository_merge_request_pipelines(merge_request_id, pipeline_id, created_at, updated_at)
      SELECT repository_merge_requests.id, repository_pipelines.id, repository_pipelines.created_at, repository_pipelines.updated_at
      FROM github_pull_requests
      JOIN repository_pipelines ON repository_pipelines.external_id = 'legacy-' || github_pull_requests.id
                               AND repository_pipelines.provider_id = #{provider_id}
      JOIN repository_merge_requests ON repository_merge_requests.web_url = github_pull_requests.github_html_url
                                    AND repository_merge_requests.provider_id = #{provider_id}
      ON CONFLICT (merge_request_id, pipeline_id) DO NOTHING
    SQL
  end
end
