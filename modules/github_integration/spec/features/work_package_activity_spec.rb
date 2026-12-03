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

# Until the GitHub integration moved into the repositories module, it commented on work packages with a
# macro that the frontend renders from the referenced pull request. New comments are plain Markdown, but
# existing journals still contain the macro, so this spec ensures that they keep rendering.
RSpec.describe "Work Package Activity Tab",
               "Legacy comments by GitHub",
               :js do
  include ActionView::Helpers::TagHelper
  include AngularHelper

  shared_let(:github_system_user) { create(:admin, firstname: "Github", lastname: "System User") }
  shared_let(:admin) { create(:admin) }

  shared_let(:project) { create(:project, enabled_module_names: Setting.default_projects_modules + %w[activity]) }
  shared_let(:work_package) { create(:work_package, project:) }

  shared_let(:pull_request_author) { create(:github_user, github_login: "i_am_the_author") }
  shared_let(:pull_request_merging_user) { create(:github_user, github_login: "i_merged") }

  let(:pull_request) { create(:github_pull_request, github_user: pull_request_author, work_packages: [work_package]) }

  let(:wp_page) { Pages::FullWorkPackage.new(work_package, project) }
  let(:activity_tab) { Components::WorkPackages::Activities.new(work_package) }

  def add_legacy_comment(state)
    notes = angular_component_tag("macro",
                                  class: "github_pull_request",
                                  inputs: { pullRequestId: pull_request.id, pullRequestState: state })

    AddWorkPackageNoteService.new(user: github_system_user, work_package:).call(notes, send_notifications: false)
  end

  def visit_activity_tab
    login_as admin
    wp_page.visit!
    wp_page.wait_for_activity_tab
  end

  context "with a comment about a merged pull request" do
    let(:pull_request) do
      create(:github_pull_request,
             github_user: pull_request_author,
             work_packages: [work_package],
             state: "closed",
             merged: true,
             merged_by: pull_request_merging_user,
             merged_at: Time.current)
    end

    before do
      add_legacy_comment("merged")
      visit_activity_tab
    end

    it "renders that the pull request was merged by the merge actor" do
      expected_merge_comment = <<~GITHUB_MERGE_COMMENT.squish
        Merged#{I18n.t('js.github_integration.pull_requests.merged_message',
                       pr_number: pull_request.number,
                       pr_link: pull_request.title,
                       repository_link: pull_request.repository,
                       pr_state: 'merged',
                       github_user_link: pull_request_merging_user.github_login)}
      GITHUB_MERGE_COMMENT

      activity_tab.expect_journal_notes(text: expected_merge_comment)
    end
  end

  context "with a comment about the work package being referenced in a pull request" do
    before do
      add_legacy_comment("referenced")
      visit_activity_tab
    end

    it "renders that the work package was referenced in the pull request" do
      expected_referenced_comment = <<~GITHUB_REFERENCED_COMMENT.squish
        Referenced#{I18n.t('js.github_integration.pull_requests.referenced_message',
                           pr_number: pull_request.number,
                           pr_link: pull_request.title,
                           repository_link: pull_request.repository,
                           pr_state: 'referenced',
                           github_user_link: pull_request_author.github_login)}
      GITHUB_REFERENCED_COMMENT

      activity_tab.expect_journal_notes(text: expected_referenced_comment)
    end
  end

  context "with a comment about any other action on a pull request" do
    before do
      add_legacy_comment("ready_for_review")
      visit_activity_tab
    end

    it "renders that the action was performed on the pull request" do
      expected_action_comment = <<~GITHUB_READY_FOR_REVIEW_COMMENT.squish
        Marked Ready For Review#{I18n.t('js.github_integration.pull_requests.message',
                                        pr_number: pull_request.number,
                                        pr_link: pull_request.title,
                                        repository_link: pull_request.repository,
                                        pr_state: 'marked ready for review',
                                        github_user_link: pull_request_author.github_login)}
      GITHUB_READY_FOR_REVIEW_COMMENT

      activity_tab.expect_journal_notes(text: expected_action_comment)
    end
  end
end
