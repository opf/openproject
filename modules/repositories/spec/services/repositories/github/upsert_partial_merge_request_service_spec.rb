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

require "spec_helper"

RSpec.describe Repositories::Github::UpsertPartialMergeRequestService do
  subject(:upsert) { described_class.new.call(issue, repository:, provider:, work_packages: [work_package]) }

  shared_let(:provider) { create(:repository_github_provider) }
  shared_let(:work_package) { create(:work_package) }
  shared_let(:other_work_package) { create(:work_package, project: work_package.project) }

  let(:pr_url) { "https://github.com/owner/repo/pull/7" }
  let(:issue_state) { "open" }
  let(:repository) { Repositories::WebhookPayload.new({ "id" => 99, "full_name" => "owner/repo" }) }
  let(:issue) do
    Repositories::WebhookPayload.new(
      {
        "number" => 7,
        "title" => "A PR title",
        "state" => issue_state,
        "updated_at" => "2026-12-01T10:00:00Z",
        "user" => { "id" => 1, "login" => "alice", "avatar_url" => "https://avatars.example.com/alice" },
        "pull_request" => { "html_url" => pr_url }
      }
    )
  end

  def merge_request = Repositories::MergeRequest.sole

  it "creates a partial merge request with the attributes of the issue" do
    upsert
    expect(merge_request).to have_attributes(
      provider:,
      external_id: nil,
      display_id: "7",
      web_url: pr_url,
      external_updated_at: Time.zone.parse("2026-12-01T10:00:00Z"),
      state: "opened",
      title: "A PR title",
      description: "",
      external_project_id: "99",
      project_name: "owner/repo",
      labels: [],
      work_packages: [work_package]
    )
  end

  it "returns the created merge request" do
    expect(upsert).to eq(merge_request)
  end

  it "creates the author as repository user" do
    upsert
    expect(merge_request.repository_user).to have_attributes(provider:, external_id: "1", username: "alice")
  end

  context "with a closed issue" do
    let(:issue_state) { "closed" }

    it "creates the merge request as closed" do
      upsert
      expect(merge_request.state).to eq("closed")
    end
  end

  context "with a tracked merge request" do
    let!(:existing) do
      create(:repository_merge_request, provider:, web_url: pr_url, external_id: "1001", state: "merged",
                                        title: "Old title", work_packages: [other_work_package])
    end

    it "only links the work package" do
      expect(upsert).to eq(existing)
      expect(existing.reload).to have_attributes(external_id: "1001", state: "merged", title: "Old title",
                                                 work_packages: contain_exactly(work_package, other_work_package))
    end
  end
end
