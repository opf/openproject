# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Work Package Activity Tab",
               "Comments by Gitlab",
               :js do
  shared_let(:gitlab_system_user) { create(:admin, firstname: "Gitlab", lastname: "System User") }
  shared_let(:admin) { create(:admin) }

  shared_let(:project) { create(:project, enabled_module_names: Setting.default_projects_modules + %w[activity]) }
  shared_let(:work_package) { create(:work_package, project:) }

  shared_let(:provider) { create(:repository_provider, url: "http://79dfcd98b723") }
  shared_let(:merge_request_author) { create(:repository_user, provider:, username: "i_am_the_author") }
  shared_let(:merge_request_merging_user) { create(:repository_user, provider:, username: "i_merged") }
  shared_let(:gitlab_html_url) { "http://79dfcd98b723/root/hot_do/-/merge_requests/4" }
  shared_let(:merge_request) do
    create(:repository_merge_request, provider:, web_url: gitlab_html_url, repository_user: merge_request_author)
  end

  def trigger_merge_request_action
    Repositories::Gitlab::NotificationHandler::MergeRequestHook.new.process(payload)

    merge_request.reload
  end

  let(:mr_description) { "Mentioning OP##{work_package.id}" }
  let(:gitlab_action) { "merge" }
  let(:mr_state) { "merged" }
  let(:mr_draft) { false }

  let(:payload) do
    {
      "open_project_user_id" => gitlab_system_user.id,
      "repository_provider_id" => provider.id,
      "object_kind" => "merge_request",
      "event_type" => "merge_request",
      "user" => {
        "id" => merge_request_merging_user.external_id,
        "name" => merge_request_merging_user.name,
        "username" => merge_request_merging_user.username,
        "avatar_url" => merge_request_merging_user.avatar_url,
        "email" => "[REDACTED]"
      },
      "object_attributes" => {
        "action" => gitlab_action,
        "assignee_id" => nil,
        "author_id" => 1,
        "created_at" => "2024-03-04 16:09:08 UTC",
        "title" => "A MR title",
        "description" => mr_description,
        "draft" => mr_draft,
        "work_in_progress" => mr_draft,
        "state" => mr_state,
        "head_pipeline_id" => nil,
        "id" => merge_request.external_id,
        "iid" => merge_request.display_id,
        "url" => gitlab_html_url,
        "updated_at" => Time.current.iso8601,
        "merge_commit_sha" => nil,
        "squash_commit_sha" => nil,
        "merged_at" => nil,
        "last_commit" => { "id" => "da1560886d4f094c3e6c9ef40349f7d38b5d27d7" }
      },
      "labels" => [],
      "project" => { "id" => 1 },
      "repository" => {
        "name" => "Hot Do",
        "url" => "git@79dfcd98b723:root/hot_do.git",
        "description" => nil,
        "homepage" => gitlab_html_url
      }
    }
  end

  let(:work_package_page) { Pages::PrimerizedSplitWorkPackage.new(work_package, project) }
  let(:activity_tab) { Components::WorkPackages::Activities.new(work_package) }

  context "when there is a merge request event" do
    before do
      trigger_merge_request_action
      login_as admin
    end

    context "and I visit the work package's activity tab" do
      before do
        work_package_page.visit_tab! "activity"
        work_package_page.ensure_page_loaded
        work_package_page.wait_for_activity_tab
      end

      let(:expected_comment) do
        "MR Merged: Merge request #{merge_request.display_id} " \
          "#{merge_request.title} for #{merge_request.project_name} has been merged by " \
          "#{merge_request_merging_user.name}."
      end

      it "renders a comment referencing the Merge Request" do
        activity_tab.expect_journal_notes(text: expected_comment)
      end
    end
  end
end
