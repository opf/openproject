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

RSpec.describe Repositories::Github::UpsertMergeRequestService do
  subject(:upsert) { described_class.new.call(pull_request, provider:, work_packages:) }

  shared_let(:provider) { create(:repository_github_provider) }
  shared_let(:work_package) { create(:work_package) }

  let(:work_packages) { [work_package] }
  let(:pr_url) { "https://github.com/owner/repo/pull/7" }
  let(:pull_request_attributes) { {} }
  let(:pull_request) do
    Repositories::WebhookPayload.new(
      {
        "id" => 1001,
        "number" => 7,
        "html_url" => pr_url,
        "state" => "open",
        "draft" => false,
        "merged" => false,
        "merged_at" => nil,
        "merge_commit_sha" => "6dcb09b5b57875f334f61aebed695e2e4193db5e",
        "title" => "A PR title",
        "body" => nil,
        "updated_at" => "2026-12-01T10:00:00Z",
        "user" => { "id" => 1, "login" => "alice", "avatar_url" => "https://avatars.example.com/alice" },
        "labels" => [{ "name" => "bug", "color" => "d73a4a" }],
        "base" => { "repo" => { "id" => 99, "full_name" => "owner/repo" } }
      }.merge(pull_request_attributes)
    )
  end

  def merge_request = Repositories::MergeRequest.sole

  it "creates a merge request with the attributes of the pull request" do
    upsert
    expect(merge_request).to have_attributes(
      provider:,
      external_id: "1001",
      display_id: "7",
      web_url: pr_url,
      external_updated_at: Time.zone.parse("2026-12-01T10:00:00Z"),
      state: "opened",
      title: "A PR title",
      description: "",
      external_project_id: "99",
      project_name: "owner/repo",
      labels: [{ "title" => "bug", "color" => "#d73a4a" }],
      work_packages: [work_package]
    )
  end

  it "returns the created merge request" do
    expect(upsert).to eq(merge_request)
  end

  it "creates the author as repository user" do
    upsert
    expect(merge_request.repository_user).to have_attributes(provider:, external_id: "1", name: "alice", username: "alice",
                                                             avatar_url: "https://avatars.example.com/alice")
  end

  context "without work packages" do
    let(:work_packages) { [] }

    it "does not create a merge request" do
      expect(upsert).to be_nil
      expect(Repositories::MergeRequest.count).to eq(0)
    end
  end

  {
    { "state" => "open", "draft" => true } => "draft",
    { "state" => "open", "draft" => false } => "opened",
    { "state" => "closed", "merged" => true } => "merged",
    { "state" => "closed", "merged" => false } => "closed"
  }.each do |attributes, expected_state|
    context "with #{attributes}" do
      let(:pull_request_attributes) { attributes }

      it "maps the state to #{expected_state}" do
        upsert
        expect(merge_request.state).to eq(expected_state)
      end
    end
  end

  context "when the pull request is merged" do
    let(:pull_request_attributes) { { "state" => "closed", "merged" => true, "merged_at" => "2026-12-02T09:30:00Z" } }

    it "stores the merge commit and the time of the merge" do
      upsert
      expect(merge_request).to have_attributes(merge_commit_sha: "6dcb09b5b57875f334f61aebed695e2e4193db5e",
                                               merged_at: Time.zone.parse("2026-12-02T09:30:00Z"))
    end
  end

  context "when the pull request is not merged" do
    it "stores neither the test merge commit nor a time of the merge" do
      upsert
      expect(merge_request).to have_attributes(merge_commit_sha: nil, merged_at: nil)
    end
  end

  context "with a partial merge request created from a comment" do
    let!(:existing) { create(:repository_merge_request, provider:, external_id: nil, web_url: pr_url) }
    let(:work_packages) { [] }

    it "completes it" do
      expect(upsert).to eq(existing)
      expect(existing.reload).to have_attributes(external_id: "1001", title: "A PR title")
    end
  end

  context "with a merge request whose URL changed, e.g. after renaming the repository" do
    let!(:existing) do
      create(:repository_merge_request, provider:, external_id: "1001", web_url: "https://github.com/owner/old/pull/7")
    end

    it "finds it by its id and updates the URL" do
      expect(upsert).to eq(existing)
      expect(existing.reload.web_url).to eq(pr_url)
    end

    context "when a comment already created a partial merge request under the new URL" do
      let(:commented_work_package) { create(:work_package, project: work_package.project) }
      let!(:partial) do
        create(:repository_merge_request, provider:, external_id: nil, web_url: pr_url,
                                          work_packages: [commented_work_package])
      end

      it "updates the URL and takes over the work packages of the partial merge request" do
        expect(upsert).to eq(existing)
        expect(existing.reload).to have_attributes(web_url: pr_url,
                                                   work_packages: contain_exactly(work_package, commented_work_package))
      end

      it "deletes the partial merge request" do
        upsert
        expect(Repositories::MergeRequest.where(id: partial.id)).not_to exist
      end
    end
  end
end
