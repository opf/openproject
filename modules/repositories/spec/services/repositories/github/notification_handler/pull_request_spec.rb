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

RSpec.describe Repositories::Github::NotificationHandler::PullRequest do
  subject(:process) { described_class.new.process(payload) }

  shared_let(:webhook_user) { create(:admin) }
  shared_let(:work_package) { create(:work_package) }
  shared_let(:other_work_package) { create(:work_package, project: work_package.project) }
  shared_let(:provider) { create(:repository_github_provider) }

  let(:pr_url) { "https://github.com/owner/repo/pull/7" }
  let(:action) { "opened" }
  let(:body) { "Mentioning OP##{work_package.id}" }
  let(:pr_state) { "open" }
  let(:merged) { false }

  let(:payload) do
    {
      "open_project_user_id" => webhook_user.id,
      "repository_provider_id" => provider.id,
      "action" => action,
      "sender" => { "id" => 2, "login" => "bob", "html_url" => "https://github.com/bob" },
      "repository" => { "id" => 99, "full_name" => "owner/repo", "html_url" => "https://github.com/owner/repo" },
      "pull_request" => {
        "id" => 1001,
        "number" => 7,
        "html_url" => pr_url,
        "state" => pr_state,
        "draft" => false,
        "merged" => merged,
        "merged_at" => merged ? "2026-12-01T10:00:00Z" : nil,
        "merge_commit_sha" => "6dcb09b5b57875f334f61aebed695e2e4193db5e",
        "title" => "A PR title",
        "body" => body,
        "updated_at" => "2026-12-01T10:00:00Z",
        "user" => {
          "id" => 1,
          "login" => "alice",
          "html_url" => "https://github.com/alice",
          "avatar_url" => "https://avatars.example.com/alice"
        },
        "merged_by" => merged ? { "id" => 2, "login" => "bob", "html_url" => "https://github.com/bob" } : nil,
        "labels" => [],
        "base" => { "repo" => { "id" => 99, "full_name" => "owner/repo" } }
      }
    }
  end

  def merge_request = Repositories::MergeRequest.find_by(web_url: pr_url)

  def last_note(work_package) = work_package.journals.reload.last.notes

  context "when a pull request mentioning a work package is opened" do
    it "creates a merge request linked to the work package" do
      process
      expect(merge_request).to have_attributes(provider:, title: "A PR title", state: "opened",
                                               work_packages: [work_package])
    end

    it "comments on the work package" do
      expect { process }.to change { work_package.journals.count }.by(1)
      expect(last_note(work_package)).to eq(
        "**PR Opened:** Pull request #7 [A PR title](#{pr_url}) for [owner/repo](https://github.com/owner/repo) " \
        "authored by [alice](https://github.com/alice) has been opened."
      )
    end
  end

  context "when a pull request without mentions is opened" do
    let(:body) { "No mention" }

    it "does not create a merge request" do
      process
      expect(merge_request).to be_nil
    end
  end

  context "when a work package is only mentioned through its URL" do
    let(:body) do
      "Fixes https://#{Setting.host_name}/projects/#{work_package.project.identifier}/work_packages/#{work_package.id}/activity"
    end

    it "creates a merge request linked to the work package" do
      process
      expect(merge_request.work_packages).to eq([work_package])
    end

    it "comments on the work package" do
      expect { process }.to change { work_package.journals.count }.by(1)
    end
  end

  context "when a work package is only mentioned with a private reference" do
    let(:body) { "PP##{work_package.id}" }

    it "does not create a merge request" do
      process
      expect(merge_request).to be_nil
    end
  end

  {
    "reopened" => "**PR Reopened:**",
    "ready_for_review" => "**PR Ready for Review:**"
  }.each do |github_action, note_start|
    context "when the pull request is #{github_action}" do
      let(:action) { github_action }

      it "comments on the mentioned work packages" do
        process
        expect(last_note(work_package)).to start_with(note_start)
      end
    end
  end

  context "when the pull request is closed" do
    let(:action) { "closed" }
    let(:pr_state) { "closed" }

    it "comments that it was closed" do
      process
      expect(merge_request.state).to eq("closed")
      expect(last_note(work_package)).to start_with("**PR Closed:**")
    end

    context "and merged" do
      let(:merged) { true }

      it "comments that it was merged" do
        process
        expect(merge_request.state).to eq("merged")
        expect(last_note(work_package)).to start_with("**PR Merged:**")
          .and end_with("has been merged by [bob](https://github.com/bob).")
      end
    end
  end

  context "with a tracked merge request" do
    let!(:existing) do
      create(:repository_merge_request, provider:, external_id: "1001", web_url: pr_url, title: "Old title",
                                        work_packages: [work_package])
    end

    context "when another action happens" do
      let(:action) { "synchronize" }

      it "updates the merge request without commenting" do
        expect { process }.not_to change { work_package.journals.count }
        expect(existing.reload.title).to eq("A PR title")
      end
    end

    context "when it was linked through a comment and is merged without mentions in the body" do
      let(:action) { "closed" }
      let(:pr_state) { "closed" }
      let(:merged) { true }
      let(:body) { "" }

      it "still updates its state" do
        process
        expect(existing.reload).to have_attributes(state: "merged", work_packages: [work_package])
      end
    end

    context "when the body is edited to mention another work package" do
      let(:action) { "edited" }
      let(:body) { "OP##{work_package.id} and OP##{other_work_package.id}" }

      it "links the newly mentioned work package" do
        process
        expect(existing.reload.work_packages).to contain_exactly(work_package, other_work_package)
      end

      it "only comments on the newly mentioned work package" do
        expect { process }.not_to change { work_package.journals.count }
        expect(last_note(other_work_package)).to start_with("**Referenced in PR:**").and include("authored by [alice]")
      end
    end
  end
end
