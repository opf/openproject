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
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Repositories
  class CheckDeployStatusJob < ApplicationJob
    # Merge requests that were not deployed within this period were probably merged into a branch
    # that is never deployed, so they are not checked anymore.
    LOOK_BACK_PERIOD = 1.month

    class Unauthorized < StandardError; end
    class ProviderUnavailable < StandardError; end

    priority_number :low

    def perform
      return unless OpenProject::FeatureDecisions.deploy_targets_active?

      DeployTarget.includes(:provider).find_each do |deploy_target|
        check_deploy_target(deploy_target)
      end
    end

    private

    def check_deploy_target(deploy_target)
      core_sha = fetch_core_sha(deploy_target)
      return if core_sha.nil?

      query = deploy_target.provider.resolve("queries.commit_contained")
      pending_merge_requests(deploy_target).find_each do |merge_request|
        check_merge_request(deploy_target, merge_request, core_sha, query)
      end
    rescue ProviderUnavailable => e
      OpenProject.logger.error("Provider could not check deploy target #{deploy_target.name}: #{e.message}")
    end

    def pending_merge_requests(deploy_target)
      deploy_target.provider.merge_requests
        .where(project_name: deploy_target.repository, merged_at: LOOK_BACK_PERIOD.ago..)
        .where.not(merge_commit_sha: nil)
        .where.not(id: deploy_target.deploy_status_checks.deployed.select(:merge_request_id))
    end

    def check_merge_request(deploy_target, merge_request, core_sha, query)
      status_check = deploy_target.deploy_status_checks.find_or_initialize_by(merge_request:)
      return if status_check.core_sha == core_sha

      input_data = Adapters::Input::CommitContained.new(repository: deploy_target.repository,
                                                        commit: merge_request.merge_commit_sha,
                                                        head: core_sha)
      result = query.call(input_data:)
      return handle_query_failure(merge_request, result.failure) if result.failure?

      deployed = result.value!

      DeployStatusCheck.transaction do
        status_check.update!(core_sha:, deployed_at: deployed ? Time.current : nil)
        comment_deployment(deploy_target, merge_request) if deployed
      end
    end

    # Failures leave the status check untouched, so the next run checks the version again.
    def handle_query_failure(merge_request, error)
      case error.code
      when :unauthorized
        # Raising makes an expired token show up in error monitoring
        raise Unauthorized, "Provider #{merge_request.provider_id} did not accept its API token: #{error.payload}"
      when :not_found
        OpenProject.logger.error("Commit of merge request #{merge_request.web_url} was not found: #{error.payload}")
      else
        # Skips the remaining merge requests of the target, as further requests would most likely fail the same way
        raise ProviderUnavailable, "#{error.code}: #{error.payload}"
      end
    end

    def comment_deployment(deploy_target, merge_request)
      user = deploy_target.provider.webhook_user || ::User.system
      note = I18n.t("repositories.deploy_targets.deployed_comment",
                    merge_request: merge_request.display_id,
                    merge_request_url: merge_request.web_url,
                    repository: merge_request.project_name,
                    deploy_target: deploy_target.name,
                    deploy_target_url: deploy_target.url)

      merge_request.work_packages.each do |work_package|
        ::AddWorkPackageNoteService.new(user:, work_package:).call(note, send_notifications: false)
      end
    end

    def fetch_core_sha(deploy_target)
      response = OpenProject.httpx
                            .plugin(:basic_auth)
                            .basic_auth("apikey", deploy_target.api_key)
                            .get("#{deploy_target.url.chomp('/')}/api/v3")

      core_sha = response.json["coreSha"] if response.is_a?(HTTPX::Response) && response.status == 200
      OpenProject.logger.error("Failed to retrieve core SHA of deploy target #{deploy_target.name}") if core_sha.blank?
      core_sha.presence
    end
  end
end
