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

RSpec.describe Repositories::Github::NotificationHandler::IssueComment do
  subject(:process) { described_class.new.process(payload) }

  shared_let(:webhook_user) { create(:admin) }
  shared_let(:work_package) { create(:work_package) }
  shared_let(:other_work_package) { create(:work_package, project: work_package.project) }
  shared_let(:provider) { create(:repository_github_provider) }

  let(:pr_url) { "https://github.com/owner/repo/pull/7" }
  let(:action) { "created" }
  let(:comment_body) { "Related to OP##{work_package.id}" }
  let(:pull_request) { { "html_url" => pr_url } }

  let(:payload) do
    {
      "open_project_user_id" => webhook_user.id,
      "repository_provider_id" => provider.id,
      "action" => action,
      "sender" => { "id" => 2, "login" => "bob", "html_url" => "https://github.com/bob" },
      "repository" => { "id" => 99, "full_name" => "owner/repo", "html_url" => "https://github.com/owner/repo" },
      "comment" => { "body" => comment_body },
      "issue" => {
        "number" => 7,
        "title" => "A PR title",
        "state" => "open",
        "updated_at" => "2026-12-01T10:00:00Z",
        "user" => {
          "id" => 1,
          "login" => "alice",
          "html_url" => "https://github.com/alice",
          "avatar_url" => "https://avatars.example.com/alice"
        },
        "pull_request" => pull_request
      }.compact
    }
  end

  def merge_request = Repositories::MergeRequest.find_by(web_url: pr_url)

  def last_note(work_package) = work_package.journals.reload.last.notes

  context "when a comment on a pull request mentions a work package" do
    it "creates a partial merge request linked to the work package" do
      process
      expect(merge_request).to have_attributes(provider:, external_id: nil, title: "A PR title",
                                               work_packages: [work_package])
    end

    it "comments on the work package" do
      expect { process }.to change { work_package.journals.count }.by(1)
      expect(last_note(work_package)).to eq(
        "**Referenced in PR:** Pull request #7 [A PR title](#{pr_url}) for [owner/repo](https://github.com/owner/repo) " \
        "authored by [alice](https://github.com/alice) referenced this work package."
      )
    end
  end

  context "when the work package is only mentioned through its URL" do
    let(:comment_body) do
      "See https://#{Setting.host_name}/projects/#{work_package.project.identifier}/work_packages/#{work_package.id}"
    end

    it "links the work package" do
      process
      expect(merge_request.work_packages).to eq([work_package])
    end
  end

  context "when the work package is only mentioned with a private reference" do
    let(:comment_body) { "PP##{work_package.id}" }

    it "does not create a merge request" do
      process
      expect(merge_request).to be_nil
    end
  end

  context "when the comment is on an issue" do
    let(:pull_request) { nil }

    it "does not create a merge request" do
      process
      expect(Repositories::MergeRequest.count).to eq(0)
    end

    it "does not comment on the work package" do
      expect { process }.not_to change { work_package.journals.count }
    end
  end

  context "when a comment is edited to mention a work package" do
    let(:action) { "edited" }

    it "comments on the work package" do
      process
      expect(last_note(work_package)).to start_with("**Referenced in PR:**")
    end
  end

  context "when a comment mentioning a work package is deleted" do
    let(:action) { "deleted" }

    it "does not create a merge request" do
      process
      expect(merge_request).to be_nil
    end

    it "does not comment on the work package" do
      expect { process }.not_to change { work_package.journals.count }
    end
  end

  context "with a tracked merge request" do
    let!(:existing) do
      create(:repository_merge_request, provider:, web_url: pr_url, state: "merged", title: "Old title",
                                        work_packages: [other_work_package])
    end

    it "links the newly mentioned work package without changing the merge request" do
      process
      expect(existing.reload).to have_attributes(state: "merged", title: "Old title",
                                                 work_packages: contain_exactly(work_package, other_work_package))
    end

    it "comments only on the newly mentioned work package" do
      expect { process }.not_to change { other_work_package.journals.count }
      expect(last_note(work_package)).to start_with("**Referenced in PR:**")
    end

    context "when the comment mentions only already linked work packages" do
      let(:comment_body) { "Still OP##{other_work_package.id}" }

      it "does not comment" do
        expect { process }.not_to change { other_work_package.journals.count }
      end
    end
  end
end
