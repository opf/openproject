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
require Rails.root.join("modules/repositories/db/migrate/20261127100000_fill_from_github")

RSpec.describe FillFromGithub, type: :model do
  subject(:migrate) { ActiveRecord::Migration.suppress_messages { described_class.migrate(:up) } }

  let(:base_url) { "https://github.example.com" }
  let(:provider) { Repositories::GithubProvider.sole }
  let(:now) { Time.zone.parse("2026-11-20 12:00:00") }

  let(:wp_one) { create(:work_package) }
  let(:wp_two) { create(:work_package, project: wp_one.project) }
  let(:github_ids) { (1..).each }

  # The GitHub tables are only written by the code this migration replaces, so the
  # spec builds their rows itself instead of relying on models that will be removed.
  def github_table(name)
    Class.new(ApplicationRecord) { self.table_name = name }
  end

  def next_github_id = github_ids.next

  def create_github_user(**attributes)
    id = next_github_id
    github_table("github_users").create!(
      {
        github_id: id,
        github_login: "user_#{id}",
        github_html_url: "#{base_url}/user_#{id}",
        github_avatar_url: "#{base_url}/avatars/#{id}"
      }.merge(attributes)
    )
  end

  def create_github_pull_request(work_packages: [], **attributes)
    id = next_github_id
    pull_request = github_table("github_pull_requests").create!(
      {
        github_id: id + 1_000_000,
        number: id,
        github_html_url: "#{base_url}/owner/repo/pull/#{id}",
        state: "open",
        repository: "owner/repo",
        github_updated_at: now,
        title: "Title #{id}",
        body: "Body #{id}",
        draft: false,
        merged: false,
        labels: []
      }.merge(attributes)
    )
    work_packages.each do |work_package|
      github_table("github_pull_requests_work_packages")
        .create!(github_pull_request_id: pull_request.id, work_package_id: work_package.id)
    end
    pull_request
  end

  def create_github_check_run(pull_request:, **attributes)
    id = next_github_id
    github_table("github_check_runs").create!(
      {
        github_pull_request_id: pull_request.id,
        github_id: id,
        github_html_url: "#{base_url}/owner/repo/runs/#{id}",
        app_id: 15368,
        github_app_owner_avatar_url: "#{base_url}/avatars/app",
        name: "rspec",
        status: "completed",
        conclusion: "success",
        started_at: now - 1.hour,
        completed_at: now
      }.merge(attributes)
    )
  end

  def merge_request_for(pull_request)
    Repositories::MergeRequest.find_by!(web_url: pull_request.github_html_url)
  end

  def pipeline_for(pull_request)
    merge_request_for(pull_request).pipelines.sole
  end

  context "without any GitHub data" do
    it "does not create a provider" do
      migrate
      expect(Repositories::Provider.count).to eq(0)
    end
  end

  context "with GitHub data", with_settings: {
    plugin_openproject_github_integration: { github_user_id: "42", webhook_secret: "it's s3cret",
                                             github_access_token: "ghp_token" }
  } do
    let!(:alice) do
      create_github_user(github_login: "alice", github_avatar_url: "#{base_url}/avatars/alice-old", updated_at: 2.days.ago)
    end
    let!(:alice_duplicate) do
      create_github_user(github_id: alice.github_id, github_login: "alice-renamed",
                         github_avatar_url: "#{base_url}/avatars/alice-new", updated_at: 1.day.ago)
    end

    let!(:pull_request) do
      create_github_pull_request(github_user_id: alice.id,
                                 labels: [{ name: "bug", color: "d73a4a" }],
                                 work_packages: [wp_one, wp_two])
    end

    it "creates a single provider with the base URL and the plugin settings" do
      migrate
      expect(provider).to have_attributes(
        name: "GitHub",
        url: base_url,
        webhook_user_id: 42,
        webhook_secret: "it's s3cret",
        api_token: "ghp_token"
      )
      expect(provider.options).not_to have_key("github_user_id")
      expect(provider.options).not_to have_key("github_access_token")
    end

    context "with blank webhook user and access token", with_settings: {
      plugin_openproject_github_integration: { github_user_id: "", webhook_secret: "it's s3cret" }
    } do
      it "marks the webhook user and API token as configured without values" do
        migrate
        expect(provider.options).to include("webhook_user_id" => nil, "api_token" => nil)
        expect(provider).to be_webhook_user_configured
        expect(provider).to be_api_token_configured
      end
    end

    it "copies duplicated GitHub users only once, keeping the most recently updated one" do
      migrate
      expect(Repositories::User.where(external_id: alice.github_id.to_s).sole).to have_attributes(
        name: "alice-renamed",
        username: "alice-renamed",
        avatar_url: "#{base_url}/avatars/alice-new",
        provider:
      )
    end

    it "copies pull requests as merge requests" do
      migrate
      expect(merge_request_for(pull_request)).to have_attributes(
        provider:,
        repository_user: Repositories::User.find_by!(external_id: alice.github_id.to_s),
        external_id: pull_request.github_id.to_s,
        external_project_id: nil,
        display_id: pull_request.number.to_s,
        state: "opened",
        project_name: "owner/repo",
        title: pull_request.title,
        description: pull_request.body,
        external_updated_at: now
      )
    end

    it "converts labels to the title and hex color format of the repositories module" do
      migrate
      expect(merge_request_for(pull_request).labels).to eq([{ "title" => "bug", "color" => "#d73a4a" }])
    end

    it "carries over the work package links" do
      migrate
      expect(merge_request_for(pull_request).work_package_ids).to contain_exactly(wp_one.id, wp_two.id)
    end

    {
      { state: "open", draft: true, merged: false } => "draft",
      { state: "open", draft: false, merged: false } => "opened",
      { state: "closed", draft: false, merged: true } => "merged",
      { state: "closed", draft: true, merged: true } => "merged",
      { state: "deployed", draft: false, merged: true } => "merged",
      { state: "closed", draft: false, merged: false } => "closed"
    }.each do |github_attributes, expected_state|
      it "maps #{github_attributes} to the #{expected_state} state" do
        other_pull_request = create_github_pull_request(**github_attributes)
        migrate
        expect(merge_request_for(other_pull_request).state).to eq(expected_state)
      end
    end

    it "copies the merge commit and the time of the merge of merged pull requests" do
      merged_pull_request = create_github_pull_request(state: "closed", merged: true, merged_at: now - 1.day,
                                                       merge_commit_sha: "6dcb09b5b57875f334f61aebed695e2e4193db5e")
      migrate
      expect(merge_request_for(merged_pull_request)).to have_attributes(
        merge_commit_sha: "6dcb09b5b57875f334f61aebed695e2e4193db5e",
        merged_at: now - 1.day
      )
    end

    it "does not copy the test merge commit of unmerged pull requests" do
      open_pull_request = create_github_pull_request(merge_commit_sha: "6dcb09b5b57875f334f61aebed695e2e4193db5e")
      migrate
      expect(merge_request_for(open_pull_request)).to have_attributes(merge_commit_sha: nil, merged_at: nil)
    end

    context "with a partial pull request created from a comment" do
      let!(:partial_pull_request) do
        create_github_pull_request(github_id: nil, body: nil, draft: nil, merged: nil, labels: nil,
                                   github_updated_at: nil, work_packages: [wp_one])
      end

      it "copies it without an external id and with defaults for the missing columns" do
        migrate
        expect(merge_request_for(partial_pull_request)).to have_attributes(
          external_id: nil,
          state: "opened",
          description: "",
          labels: [],
          external_updated_at: partial_pull_request.reload.updated_at,
          work_package_ids: [wp_one.id]
        )
      end
    end

    context "without check runs" do
      it "does not create a pipeline" do
        migrate
        expect(Repositories::Pipeline.count).to eq(0)
      end
    end

    context "with check runs" do
      let!(:failed_run) do
        create_github_check_run(pull_request:, conclusion: "failure", started_at: now - 3.hours, completed_at: now - 2.hours)
      end
      let!(:rerun) { create_github_check_run(pull_request:, started_at: now - 1.hour, completed_at: now) }
      let!(:lint_run) do
        create_github_check_run(pull_request:, app_id: 999, name: "lint", conclusion: "neutral",
                                started_at: now - 90.minutes, completed_at: now - 30.minutes)
      end

      it "creates one legacy pipeline per pull request" do
        migrate
        expect(pipeline_for(pull_request)).to have_attributes(
          provider:,
          repository_user: nil,
          external_id: "legacy-#{pull_request.id}",
          external_project_id: "owner/repo",
          web_url: "#{pull_request.github_html_url}/checks",
          started_at: now - 90.minutes,
          completed_at: now
        )
      end

      it "copies only the latest run of each check as a job of the legacy pipeline" do
        migrate
        expect(pipeline_for(pull_request).jobs.pluck(:external_id, :external_source_id, :name, :status, :web_url))
          .to contain_exactly(
            [rerun.github_id.to_s, "15368", "rspec", "success", rerun.github_html_url],
            [lint_run.github_id.to_s, "999", "lint", "success", lint_run.github_html_url]
          )
      end

      it "derives the pipeline status from the latest runs only" do
        migrate
        expect(pipeline_for(pull_request).status).to eq("success")
      end

      context "when a check is still running" do
        let!(:running_run) do
          create_github_check_run(pull_request:, name: "cucumber", status: "in_progress", conclusion: nil,
                                  started_at: now, completed_at: nil)
        end

        it "marks the pipeline as running and not completed" do
          migrate
          expect(pipeline_for(pull_request)).to have_attributes(status: "running", completed_at: nil)
        end

        it "keeps the job open" do
          migrate
          expect(pipeline_for(pull_request).jobs.find_by!(external_id: running_run.github_id.to_s))
            .to have_attributes(status: "running", completed_at: nil)
        end

        context "and another check failed" do
          let!(:failed_lint_run) do
            create_github_check_run(pull_request:, app_id: 999, name: "lint", conclusion: "failure",
                                    started_at: now - 10.minutes, completed_at: now - 5.minutes)
          end

          it "marks the pipeline as failed even though it is not completed" do
            migrate
            expect(pipeline_for(pull_request)).to have_attributes(status: "failed", completed_at: nil)
          end
        end
      end

      context "when a check run never started" do
        let!(:queued_run) do
          create_github_check_run(pull_request:, name: "queued", status: "queued", conclusion: nil,
                                  started_at: nil, completed_at: nil)
        end

        it "uses the creation time as start of the job" do
          migrate
          expect(pipeline_for(pull_request).jobs.find_by!(external_id: queued_run.github_id.to_s))
            .to have_attributes(status: "pending", started_at: queued_run.reload.created_at)
        end
      end
    end

    {
      ["queued", nil] => "pending",
      ["in_progress", nil] => "running",
      %w[completed success] => "success",
      %w[completed neutral] => "success",
      %w[completed failure] => "failed",
      %w[completed timed_out] => "failed",
      %w[completed cancelled] => "canceled",
      %w[completed stale] => "canceled",
      %w[completed skipped] => "skipped",
      %w[completed action_required] => "manual"
    }.each do |(status, conclusion), expected_status|
      it "maps a check run with status #{status} and conclusion #{conclusion.inspect} to #{expected_status}" do
        create_github_check_run(pull_request:, status:, conclusion:)
        migrate
        expect(pipeline_for(pull_request)).to have_attributes(status: expected_status)
        expect(pipeline_for(pull_request).jobs.sole).to have_attributes(status: expected_status)
      end
    end

    describe "rolling back" do
      before { create_github_check_run(pull_request:) }

      it "removes the provider and everything migrated for it" do
        migrate
        ActiveRecord::Migration.suppress_messages { described_class.migrate(:down) }

        expect(Repositories::Provider.count).to eq(0)
        expect(Repositories::User.count).to eq(0)
        expect(Repositories::MergeRequest.count).to eq(0)
        expect(Repositories::MergeRequestWorkPackage.count).to eq(0)
        expect(Repositories::Pipeline.count).to eq(0)
        expect(Repositories::PipelineJob.count).to eq(0)
      end

      context "when a GitLab provider already exists" do
        let!(:gitlab_merge_request) { create(:repository_merge_request) }

        it "keeps the GitLab provider and its data" do
          migrate
          ActiveRecord::Migration.suppress_messages { described_class.migrate(:down) }

          expect(Repositories::Provider.all).to contain_exactly(gitlab_merge_request.provider)
          expect(Repositories::User.all).to contain_exactly(gitlab_merge_request.repository_user)
          expect(Repositories::MergeRequest.all).to contain_exactly(gitlab_merge_request)
        end
      end
    end
  end
end
