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

RSpec.describe Repositories::Github::NotificationHandler::CheckRun do
  subject(:process) { described_class.new.process(payload) }

  shared_let(:provider) { create(:repository_github_provider) }

  let!(:merge_request) { create(:repository_merge_request, provider:, external_id: "1001") }
  let(:pull_requests) { [{ "id" => 1001, "number" => 7 }] }

  let(:payload) do
    {
      "open_project_user_id" => 1,
      "repository_provider_id" => provider.id,
      "action" => "completed",
      "repository" => { "id" => 99, "full_name" => "owner/repo", "html_url" => "https://github.com/owner/repo" },
      "check_run" => {
        "id" => 5001,
        "head_sha" => "abc123",
        "name" => "rspec",
        "status" => "completed",
        "conclusion" => "success",
        "html_url" => "https://github.com/owner/repo/runs/5001",
        "started_at" => "2026-12-01T10:00:00Z",
        "completed_at" => "2026-12-01T10:10:00Z",
        "app" => { "id" => 15368 },
        "pull_requests" => pull_requests
      }
    }
  end

  it "creates a pipeline for the commit linked to the merge request" do
    process
    expect(Repositories::Pipeline.sole).to have_attributes(external_id: "abc123", merge_requests: [merge_request])
  end

  context "with several pull requests of which one is tracked" do
    let(:pull_requests) { [{ "id" => 999, "number" => 6 }, { "id" => 1001, "number" => 7 }] }

    it "links the pipeline to the tracked merge request" do
      process
      expect(Repositories::Pipeline.sole.merge_requests).to eq([merge_request])
    end
  end

  context "with several tracked pull requests" do
    let!(:other_merge_request) { create(:repository_merge_request, provider:, external_id: "1002") }
    let(:pull_requests) { [{ "id" => 1001, "number" => 7 }, { "id" => 1002, "number" => 8 }] }

    it "links the pipeline to all of them" do
      process
      expect(Repositories::Pipeline.sole.merge_requests).to contain_exactly(merge_request, other_merge_request)
    end
  end

  context "with an untracked pull request" do
    let(:pull_requests) { [{ "id" => 999, "number" => 6 }] }

    it "does not create a pipeline" do
      process
      expect(Repositories::Pipeline.count).to eq(0)
    end
  end

  context "with a partial merge request for the pull request" do
    let!(:merge_request) { create(:repository_merge_request, provider:, external_id: nil, display_id: "7") }

    it "does not create a pipeline" do
      process
      expect(Repositories::Pipeline.count).to eq(0)
    end
  end

  context "without pull requests, e.g. for a pull request from a fork" do
    let(:pull_requests) { [] }

    it "does not create a pipeline" do
      process
      expect(Repositories::Pipeline.count).to eq(0)
    end
  end
end
