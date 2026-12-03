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
  # Comments on pull requests are sent as issue_comment events. Their payload contains the pull request
  # as an issue, which lacks most pull request data, including its ID. Merge requests created from it
  # are completed by the next pull_request event.
  class UpsertPartialMergeRequestService
    def call(issue, repository:, provider:, work_packages:)
      merge_request = find(issue, provider:) || provider.merge_requests.new(new_params(issue, repository, provider))
      merge_request.update!(work_packages: merge_request.work_packages | work_packages)
      merge_request
    end

    def find(issue, provider:)
      provider.merge_requests.find_by(web_url: issue.pull_request.html_url)
    end

    private

    def new_params(issue, repository, provider)
      {
        repository_user: UpsertRepositoryUserService.new.call(issue.user, provider:),
        display_id: issue.number.to_s,
        web_url: issue.pull_request.html_url,
        external_updated_at: issue.updated_at,
        # the issue_comment webhook does not allow us to recognize drafts or merged PRs
        state: issue.state == "open" ? "opened" : "closed",
        title: issue.title.to_s,
        external_project_id: repository.id.to_s,
        project_name: repository.full_name
      }
    end
  end
end
