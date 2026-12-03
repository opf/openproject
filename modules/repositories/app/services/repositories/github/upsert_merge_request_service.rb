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

module Repositories::Github
  class UpsertMergeRequestService
    def call(pull_request, provider:, work_packages: [])
      merge_request = find(pull_request, provider:) || provider.merge_requests.new
      return if merge_request.new_record? && work_packages.empty?

      Repositories::MergeRequest.transaction do
        work_packages |= remove_partial_duplicate(merge_request, pull_request, provider)
        merge_request.update!(work_packages: merge_request.work_packages | work_packages,
                              **extract_params(pull_request, provider))
      end
      merge_request
    end

    def find(pull_request, provider:)
      provider.merge_requests.find_by(external_id: pull_request.id.to_s) ||
        provider.merge_requests.find_by(web_url: pull_request.html_url)
    end

    private

    # After a repository was renamed, comments can create a partial merge request under the new URL
    # before the next pull_request event updates the URL of the already existing merge request.
    # This method is used to find and remove such duplicates.
    def remove_partial_duplicate(merge_request, pull_request, provider)
      return [] if merge_request.new_record? || merge_request.web_url == pull_request.html_url

      duplicate = provider.merge_requests.find_by(external_id: nil, web_url: pull_request.html_url)
      return [] if duplicate.nil?

      duplicate.work_packages.to_a.tap { duplicate.destroy! }
    end

    def extract_params(pull_request, provider) # rubocop:disable Metrics/AbcSize
      repository = pull_request.base.repo

      {
        external_id: pull_request.id.to_s,
        repository_user: UpsertRepositoryUserService.new.call(pull_request.user, provider:),
        display_id: pull_request.number.to_s,
        web_url: pull_request.html_url,
        external_updated_at: pull_request.updated_at,
        state: state(pull_request),
        title: pull_request.title.to_s,
        description: pull_request.body.to_s,
        external_project_id: repository.id.to_s,
        project_name: repository.full_name,
        labels: pull_request.labels.map { |label| { title: label.name, color: "##{label.color}" } },
        # For unmerged pull requests GitHub sends the SHA of a test merge commit that never lands anywhere
        merge_commit_sha: pull_request.merged ? pull_request.merge_commit_sha : nil,
        merged_at: pull_request.merged_at
      }
    end

    def state(pull_request)
      if pull_request.merged
        "merged"
      elsif pull_request.state == "open"
        pull_request.draft ? "draft" : "opened"
      else
        "closed"
      end
    end
  end
end
