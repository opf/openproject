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

require "spec_helper"

RSpec.describe Repositories::CheckDeployStatusJob, :webmock, with_flag: { deploy_targets: true } do
  subject(:perform) { described_class.perform_now }

  shared_let(:webhook_user) { create(:admin) }
  shared_let(:provider) { create(:repository_github_provider, webhook_user_id: webhook_user.id) }
  shared_let(:work_package) { create(:work_package) }

  let(:core_sha) { "663f3a128aef9c0b031cbd59bb6f740ee50130a7" }
  let(:merge_commit_sha) { "576e25f7befffa5fc02a4311704e9894a5c9bdd4" }
  let(:compare_status) { "ahead" }

  let!(:deploy_target) do
    create(:repository_deploy_target, provider:, name: "The Target", url: "https://target.example.com", api_key: "key")
  end
  let!(:merge_request) do
    create(:repository_merge_request, provider:, project_name: "opf/openproject", display_id: "42",
                                      web_url: "https://github.com/opf/openproject/pull/42",
                                      state: "merged", merged_at: 1.day.ago, merge_commit_sha:,
                                      work_packages: [work_package])
  end

  let!(:core_sha_request) do
    stub_request(:get, "https://target.example.com/api/v3")
      .with(basic_auth: %w[apikey key])
      .to_return(status: 200, body: { coreSha: core_sha }.to_json, headers: { "Content-Type" => "application/json" })
  end
  let!(:compare_request) do
    stub_request(:get, "https://api.github.com/repos/opf/openproject/compare/#{merge_commit_sha}...#{core_sha}?per_page=1")
      .to_return(status: 200, body: { status: compare_status }.to_json, headers: { "Content-Type" => "application/json" })
  end

  def status_check = Repositories::DeployStatusCheck.find_by(deploy_target:, merge_request:)

  def last_note = work_package.journals.reload.last.notes

  context "when the deployed version contains the merge request" do
    it "marks the merge request as deployed to the target" do
      perform
      expect(status_check).to have_attributes(core_sha:, deployed_at: be_present)
    end

    it "comments on the work packages of the merge request" do
      perform
      expect(last_note).to eq("[opf/openproject#42](https://github.com/opf/openproject/pull/42) deployed to " \
                              "[The Target](https://target.example.com)")
      expect(work_package.journals.last.user).to eq(webhook_user)
    end

    it "does not check it again on the next run" do
      perform
      perform
      expect(compare_request).to have_been_made.once
    end
  end

  context "when the deployed version does not contain the merge request yet" do
    let(:compare_status) { "behind" }

    it "remembers the checked version without marking the merge request as deployed" do
      perform
      expect(status_check).to have_attributes(core_sha:, deployed_at: nil)
    end

    it "does not comment" do
      expect { perform }.not_to change { work_package.journals.count }
    end

    it "does not check the same version again" do
      perform
      perform
      expect(compare_request).to have_been_made.once
    end
  end

  context "when GitHub cannot compare the commits" do
    let!(:compare_request) do
      stub_request(:get, "https://api.github.com/repos/opf/openproject/compare/#{merge_commit_sha}...#{core_sha}?per_page=1")
        .to_return(status: 500, body: "")
    end

    it "does not remember the version, so the next run checks it again" do
      perform
      expect(status_check).to be_nil
    end
  end

  context "when GitHub does not know the commit" do
    let!(:compare_request) do
      stub_request(:get, "https://api.github.com/repos/opf/openproject/compare/#{merge_commit_sha}...#{core_sha}?per_page=1")
        .to_return(status: 404, body: "")
    end

    it "continues with the next merge request" do
      other = create(:repository_merge_request, provider:, project_name: "opf/openproject", state: "merged",
                                                merged_at: 1.day.ago, merge_commit_sha: "abc")
      other_request = stub_request(:get, "https://api.github.com/repos/opf/openproject/compare/abc...#{core_sha}?per_page=1")
        .to_return(status: 200, body: { status: "ahead" }.to_json, headers: { "Content-Type" => "application/json" })

      perform
      expect(other_request).to have_been_made
      expect(Repositories::DeployStatusCheck.find_by(deploy_target:, merge_request: other)).to be_present
    end
  end

  context "when GitHub does not accept the API token" do
    let!(:compare_request) do
      stub_request(:get, "https://api.github.com/repos/opf/openproject/compare/#{merge_commit_sha}...#{core_sha}?per_page=1")
        .to_return(status: 401, body: "")
    end

    it "raises to make the problem visible" do
      expect { perform }.to raise_error(described_class::Unauthorized)
    end
  end

  context "with a deploy target of a provider that cannot check commits" do
    let(:gitlab_provider) { create(:repository_provider) }
    let!(:deploy_target) do
      create(:repository_deploy_target, provider: gitlab_provider, url: "https://gitlab-target.example.com", api_key: "key")
    end
    let!(:github_target) do
      create(:repository_deploy_target, provider:, url: "https://target.example.com", api_key: "key")
    end

    before do
      stub_request(:get, "https://gitlab-target.example.com/api/v3")
        .to_return(status: 200, body: { coreSha: core_sha }.to_json, headers: { "Content-Type" => "application/json" })
      create(:repository_merge_request, provider: gitlab_provider, project_name: "opf/openproject", state: "merged",
                                        merged_at: 1.day.ago, merge_commit_sha:)
    end

    it "still checks the other deploy targets" do
      perform
      expect(Repositories::DeployStatusCheck.find_by(deploy_target: github_target, merge_request:)).to be_present
    end
  end

  context "when the core SHA of the target cannot be retrieved" do
    let!(:core_sha_request) do
      stub_request(:get, "https://target.example.com/api/v3").to_return(status: 401, body: "")
    end

    it "does not check any merge request" do
      perform
      expect(compare_request).not_to have_been_made
    end
  end

  context "when the merge request was already deployed to the target" do
    before { create(:repository_deploy_status_check, deploy_target:, merge_request:, deployed_at: 1.hour.ago) }

    it "does not check it" do
      perform
      expect(compare_request).not_to have_been_made
    end
  end

  {
    "of another repository" => { project_name: "opf/website" },
    "merged too long ago" => { merged_at: 2.months.ago },
    "not merged" => { merged_at: nil, merge_commit_sha: nil, state: "opened" }
  }.each do |description, attributes|
    context "with a merge request #{description}" do
      before { merge_request.update!(attributes) }

      it "does not check it" do
        perform
        expect(compare_request).not_to have_been_made
      end
    end
  end

  context "without the feature flag", with_flag: { deploy_targets: false } do
    it "does nothing" do
      perform
      expect(core_sha_request).not_to have_been_made
    end
  end
end
