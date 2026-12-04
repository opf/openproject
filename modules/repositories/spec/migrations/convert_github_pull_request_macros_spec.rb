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
require Rails.root.join("modules/repositories/db/migrate/20261204100000_convert_github_pull_request_macros")

RSpec.describe ConvertGithubPullRequestMacros, type: :model do
  subject(:migrate) { ActiveRecord::Migration.suppress_messages { described_class.migrate(:up) } }

  let(:user) { create(:user, language: "en") }
  let(:work_package) { create(:work_package) }
  let!(:journal) { create(:work_package_journal, journable: work_package, version: 2, user:, notes:) }

  let(:author) { create_github_user(github_login: "alice") }
  let(:merger) { create_github_user(github_login: "bob") }
  let(:pull_request) { create_github_pull_request(github_user_id: author.id, merged_by_id: merger.id) }
  let(:state) { "referenced" }
  let(:notes) { macro(pull_request.id, state) }

  let(:pr_link) { "[A PR title](https://github.com/owner/repo/pull/7)" }
  let(:repository_link) { "[owner/repo](https://github.com/owner/repo)" }

  # The GitHub tables are only written by the code that produced the macros, so the
  # spec builds their rows itself instead of relying on models that will be removed.
  def github_table(name)
    Class.new(ApplicationRecord) { self.table_name = name }
  end

  def create_github_user(github_login:)
    github_table("github_users").create!(
      github_id: github_login.sum,
      github_login:,
      github_html_url: "https://github.com/#{github_login}",
      github_avatar_url: "https://avatars.example.com/#{github_login}"
    )
  end

  def create_github_pull_request(**attributes)
    github_table("github_pull_requests").create!(
      {
        github_id: 1001,
        number: 7,
        github_html_url: "https://github.com/owner/repo/pull/7",
        state: "open",
        repository: "owner/repo",
        repository_html_url: "https://github.com/owner/repo",
        title: "A PR title"
      }.merge(attributes)
    )
  end

  # Built like the removed code built it, through angular_component_tag
  def macro(id, state)
    %(<macro class="github_pull_request op-angular-component" data-pull-request-id="#{id}" ) +
      %(data-pull-request-state="&quot;#{state}&quot;"></macro>)
  end

  def converted_notes = journal.reload.notes

  it "converts a referenced macro naming the author" do
    migrate
    expect(converted_notes).to eq(
      "**Referenced in PR:** Pull request #7 #{pr_link} for #{repository_link} " \
      "authored by [alice](https://github.com/alice) referenced this work package."
    )
  end

  {
    "opened" => "**PR Opened:**",
    "closed" => "**PR Closed:**",
    "ready_for_review" => "**PR Ready for Review:**"
  }.each do |macro_state, note_start|
    context "with an #{macro_state} macro" do
      let(:state) { macro_state }

      it "converts it naming the author" do
        migrate
        expect(converted_notes).to start_with(note_start)
          .and include("authored by [alice](https://github.com/alice)")
      end
    end
  end

  context "with a merged macro" do
    let(:state) { "merged" }

    it "names the user who merged" do
      migrate
      expect(converted_notes).to eq(
        "**PR Merged:** Pull request #7 #{pr_link} for #{repository_link} " \
        "has been merged by [bob](https://github.com/bob)."
      )
    end

    context "when the user who merged is unknown" do
      let(:pull_request) { create_github_pull_request(github_user_id: author.id) }

      it "keeps the macro" do
        migrate
        expect(converted_notes).to eq(notes)
      end
    end
  end

  context "when the pull request no longer exists" do
    let(:notes) { macro(pull_request.id + 1, state) }

    it "keeps the macro" do
      migrate
      expect(converted_notes).to eq(notes)
    end
  end

  context "with an unknown state" do
    let(:state) { "draft" }

    it "keeps the macro" do
      migrate
      expect(converted_notes).to eq(notes)
    end
  end

  context "when the pull request has no repository URL" do
    let(:pull_request) { create_github_pull_request(github_user_id: author.id, repository_html_url: nil) }

    it "derives it from the pull request URL" do
      migrate
      expect(converted_notes).to include("for #{repository_link}")
    end
  end

  context "when the macro is surrounded by other text" do
    let(:notes) { "Before\n#{macro(pull_request.id, state)}\nAfter" }

    it "only replaces the macro" do
      migrate
      expect(converted_notes).to start_with("Before\n**Referenced in PR:**").and end_with("work package.\nAfter")
    end
  end

  context "with a note without macro" do
    let(:notes) { "Just mentioning github_pull_request" }

    it "keeps it" do
      migrate
      expect(converted_notes).to eq("Just mentioning github_pull_request")
    end
  end

  describe "language" do
    before do
      allow(I18n).to receive(:t) { |key, **| "#{I18n.locale}:#{key}" }
    end

    context "when the author of the comment has a language" do
      let(:user) { create(:user, language: "de") }

      it "converts in that language" do
        migrate
        expect(converted_notes).to eq("de:repositories.github.pull_request_comment.referenced")
      end
    end

    context "when the author of the comment has no language", with_settings: { default_language: "fr" } do
      let(:user) { create(:user, language: "") }

      it "converts in the default language" do
        migrate
        expect(converted_notes).to eq("fr:repositories.github.pull_request_comment.referenced")
      end
    end
  end
end
