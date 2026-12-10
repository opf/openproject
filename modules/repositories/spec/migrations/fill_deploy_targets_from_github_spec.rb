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
require Rails.root.join("modules/repositories/db/migrate/20261209100001_fill_deploy_targets_from_github")

RSpec.describe FillDeployTargetsFromGithub, type: :model do
  subject(:migrate) { ActiveRecord::Migration.suppress_messages { described_class.migrate(:up) } }

  let(:core_sha) { "b86f391bf02c345e934ca8a945d83fc82d2063ef" }
  let(:pr_numbers) { (1..).each }

  # The old tables are only written by the code this migration replaces, so the
  # spec builds their rows itself instead of relying on models that will be removed.
  def old_table(name)
    Class.new(ApplicationRecord) do
      self.table_name = name
      self.inheritance_column = nil
    end
  end

  def create_old_deploy_target(host)
    old_table("deploy_targets").create!(type: "OpenProject", host:, options: { api_key: "key-of-#{host}" })
  end

  # Creates an old pull request and the merge request FillFromGithub created from it
  def create_pull_request(provider, state:)
    number = pr_numbers.next
    url = "https://github.com/opf/openproject/pull/#{number}"
    pull_request = old_table("github_pull_requests").create!(number:, github_html_url: url, state:,
                                                             repository: "opf/openproject")
    merge_request = create(:repository_merge_request, provider:, web_url: url)
    [pull_request, merge_request]
  end

  context "without a GitHub provider" do
    before { create_old_deploy_target("target-a.example.com") }

    it "does not create deploy targets" do
      migrate
      expect(Repositories::DeployTarget.count).to eq(0)
    end
  end

  context "with a GitHub provider" do
    let!(:provider) { create(:repository_github_provider) }
    let!(:target_a) { create_old_deploy_target("target-a.example.com") }
    let!(:target_b) { create_old_deploy_target("target-b.example.com") }

    def new_target(host) = Repositories::DeployTarget.find_by!(url: "https://#{host}")

    it "copies the deploy targets to the provider and the repository the old job checked, named after their host" do
      migrate
      expect(Repositories::DeployTarget.all).to contain_exactly(
        have_attributes(provider:, type: "OpenProject", repository: "opf/openproject", name: "target-a.example.com",
                        url: "https://target-a.example.com", api_key: "key-of-target-a.example.com"),
        have_attributes(provider:, type: "OpenProject", repository: "opf/openproject", name: "target-b.example.com",
                        url: "https://target-b.example.com", api_key: "key-of-target-b.example.com")
      )
    end

    it "marks deployed pull requests as deployed to all targets" do
      pull_request, merge_request = create_pull_request(provider, state: "deployed")
      pull_request.reload
      migrate
      expect(merge_request.deploy_status_checks).to contain_exactly(
        have_attributes(deploy_target: new_target("target-a.example.com"), core_sha: nil,
                        deployed_at: pull_request.updated_at),
        have_attributes(deploy_target: new_target("target-b.example.com"), core_sha: nil,
                        deployed_at: pull_request.updated_at)
      )
    end

    it "carries over the last checked core SHA of pending status checks" do
      pull_request, merge_request = create_pull_request(provider, state: "closed")
      old_table("deploy_status_checks").create!(deploy_target_id: target_b.id, github_pull_request_id: pull_request.id,
                                                core_sha:)
      migrate
      expect(merge_request.deploy_status_checks.sole).to have_attributes(
        deploy_target: new_target("target-b.example.com"), core_sha:, deployed_at: nil
      )
    end

    it "does not create status checks for pull requests that were neither deployed nor checked" do
      _, merge_request = create_pull_request(provider, state: "closed")
      migrate
      expect(merge_request.deploy_status_checks).to be_empty
    end
  end
end
