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

RSpec.describe Repositories::Gitlab::NotificationHandler::PushHook do
  subject(:process) { handler_instance.process(payload) }

  shared_let(:gitlab_system_user) { create(:admin) }
  shared_let(:work_package) { create(:work_package) }
  shared_let(:provider) { create(:repository_provider, url: "http://c7e7cd2d54c3") }

  let(:handler_instance) { described_class.new }

  let(:commit_title) { "Mentioning OP##{work_package.id}" }
  let(:commit_message) { "Mentioning OP##{work_package.id}\n\nSome commit message\n" }
  let(:payload) do
    {
      "object_kind" => "push",
      "event_name" => "push",
      "before" => "76e703f64c13245bdacf66737d99a52f08f3d727",
      "after" => "a265d6b7bcf836b77ed9e32f824b231585c6a355",
      "ref" => "refs/heads/main",
      "ref_protected" => true,
      "checkout_sha" => "a265d6b7bcf836b77ed9e32f824b231585c6a355",
      "message" => nil,
      "user_id" => 1,
      "user_name" => "Administrator",
      "user_username" => "root",
      "user_email" => "root@example.com",
      "user_avatar" => "https://www.gravatar.com/avatar/65a222b844ced567fe0ed2594c0b4abdf62efa1322a385c919c41e7bbc16d4fc?s=80&d=identicon",
      "project_id" => 1,
      "project" =>
        {
          "id" => 1,
          "name" => "Test",
          "description" => nil,
          "web_url" => "http://c7e7cd2d54c3/openprojecttest/test",
          "avatar_url" => nil,
          "git_ssh_url" => "git@c7e7cd2d54c3:openprojecttest/test.git",
          "git_http_url" => "http://c7e7cd2d54c3/openprojecttest/test.git",
          "namespace" => "openprojecttest",
          "visibility_level" => 10,
          "path_with_namespace" => "openprojecttest/test",
          "default_branch" => "main",
          "ci_config_path" => nil,
          "homepage" => "http://c7e7cd2d54c3/openprojecttest/test",
          "url" => "git@c7e7cd2d54c3:openprojecttest/test.git",
          "ssh_url" => "git@c7e7cd2d54c3:openprojecttest/test.git",
          "http_url" => "http://c7e7cd2d54c3/openprojecttest/test.git"
        },
      "commits" => [
        {
          "id" => "a265d6b7bcf836b77ed9e32f824b231585c6a355",
          "message" => commit_message,
          "title" => commit_title,
          "timestamp" => "2024-07-22T11:18:29+02:00",
          "url" => "http://c7e7cd2d54c3/openprojecttest/test/-/commit/a265d6b7bcf836b77ed9e32f824b231585c6a355",
          "author" => { "name" => "Some committer", "email" => "some_committer@example.com" },
          "added" => [],
          "modified" => ["CHANGELOG"],
          "removed" => []
        }
      ],
      "total_commits_count" => 1,
      "push_options" => {},
      "repository" =>
        {
          "name" => "Test",
          "url" => "git@c7e7cd2d54c3:openprojecttest/test.git",
          "description" => nil,
          "homepage" => "http://c7e7cd2d54c3/openprojecttest/test",
          "git_http_url" => "http://c7e7cd2d54c3/openprojecttest/test.git",
          "git_ssh_url" => "git@c7e7cd2d54c3:openprojecttest/test.git",
          "visibility_level" => 10
        },
      "open_project_user_id" => gitlab_system_user.id,
      "repository_provider_id" => provider.id
    }
  end

  before do
    allow(handler_instance).to receive(:comment_on_referenced_work_packages).and_return(nil)
  end

  context "when a branch is created" do
    let(:branch_name) { "bug/#{work_package.id}-fix-the-thing" }

    before do
      payload["before"] = "0" * 40
      payload["ref"] = "refs/heads/#{branch_name}"
    end

    it "creates a branch linked to the work package" do
      expect { process }.to change(Repositories::Branch, :count).by(1)

      branch = Repositories::Branch.last
      expect(branch).to have_attributes(
        provider:,
        name: branch_name,
        work_package:,
        external_project_id: "1",
        project_name: "Test",
        project_web_url: "http://c7e7cd2d54c3/openprojecttest/test"
      )
      expect(branch.web_url).to eq("http://c7e7cd2d54c3/openprojecttest/test/-/tree/#{branch_name}")
    end

    it "records the pusher as a repository user" do
      expect { process }.to change(Repositories::User, :count).by(1)

      expect(Repositories::Branch.last.repository_user).to have_attributes(
        provider:,
        external_id: "1",
        name: "Administrator",
        username: "root",
        avatar_url: payload["user_avatar"]
      )
    end

    it "keeps the existing record when the same create event arrives twice" do
      process

      expect { described_class.new.process(payload) }.not_to change(Repositories::Branch, :count)
    end

    context "when the branch name references no work package" do
      let(:branch_name) { "chore/update-readme" }

      it "creates nothing" do
        expect { process }.not_to change(Repositories::Branch, :count)
      end
    end

    context "when the branch name buries a semantic identifier" do
      let(:work_package) { create(:work_package).tap { it.update_columns(identifier: "PROJ-42") } }
      let(:branch_name) { "update-on-proj-42-send-invitation-to-speakers" }

      it "still matches the work package" do
        expect { process }.to change(Repositories::Branch, :count).by(1)
        expect(Repositories::Branch.last.work_package).to eq(work_package)
      end
    end

    context "when the branch name buries a bare number" do
      let(:branch_name) { "bump-timeout-to-#{work_package.id}" }

      it "creates nothing, since any number would match some work package" do
        expect { process }.not_to change(Repositories::Branch, :count)
      end
    end

    context "when the repository uses SHA-256 object names" do
      before { payload["before"] = "0" * 64 }

      it "still detects the branch as created" do
        expect { process }.to change(Repositories::Branch, :count).by(1)
      end
    end

    context "when the branch name uses a semantic identifier" do
      let(:work_package) { create(:work_package).tap { it.update_columns(identifier: "PROJ-42") } }
      let(:branch_name) { "bug/proj-42-fix-the-thing" }

      it "matches the work package despite the lowercased branch name" do
        expect { process }.to change(Repositories::Branch, :count).by(1)
        expect(Repositories::Branch.last.work_package).to eq(work_package)
      end
    end
  end

  context "when branch tracking fails" do
    let(:branch_name) { "bug/#{work_package.id}-fix-the-thing" }
    let(:error) { ActiveRecord::RecordNotUnique.new("boom") }

    before do
      payload["before"] = "0" * 40
      payload["ref"] = "refs/heads/#{branch_name}"
      allow(Repositories::Gitlab::TrackBranchService)
        .to receive(:new).and_raise(error)
      allow(OpenProject.logger).to receive(:error)
    end

    it "reports the error and still processes the commits in the same push" do
      expect { process }.not_to raise_error

      expect(OpenProject.logger)
        .to have_received(:error)
        .with(/Failed to track Gitlab branch/, hash_including(exception: error))
      expect(handler_instance).to have_received(:comment_on_referenced_work_packages)
    end

    context "when the failure is not a database error" do
      let(:error) { NoMethodError.new("boom") }

      it "lets the error through" do
        expect { process }.to raise_error(NoMethodError)
      end
    end
  end

  context "when a branch is deleted" do
    let(:branch_name) { "bug/#{work_package.id}-fix-the-thing" }

    before do
      payload["after"] = "0" * 40
      payload["ref"] = "refs/heads/#{branch_name}"
    end

    it "destroys the tracked branch" do
      create(:repository_branch, provider:, work_package:, external_project_id: "1", name: branch_name)

      expect { process }.to change(Repositories::Branch, :count).by(-1)
    end

    it "keeps a branch of the same name tracked for another provider" do
      create(:repository_branch, work_package:, external_project_id: "1", name: branch_name)

      expect { process }.not_to change(Repositories::Branch, :count)
    end

    it "does nothing when the branch was never tracked" do
      expect { process }.not_to change(Repositories::Branch, :count)
    end
  end

  context "when the created ref is not a branch" do
    before do
      payload["before"] = "0" * 40
      payload["ref"] = "refs/tags/v1.0-#{work_package.id}"
    end

    it "tracks nothing" do
      expect { process }.not_to change(Repositories::Branch, :count)
    end
  end

  context "with a regular push" do
    let(:comment) do
      "**Pushed in main:** [Administrator]" \
        "(https://www.gravatar.com/avatar/65a222b844ced567fe0ed2594c0b4abdf62efa1322a385c919c41e7bbc16d4fc?s=80&d=identicon) " \
        "pushed [a265d6b7](http://c7e7cd2d54c3/openprojecttest/test/-/commit/a265d6b7bcf836b77ed9e32f824b231585c6a355) " \
        "to [Test](http://c7e7cd2d54c3/openprojecttest/test) at 2024-07-22T11:18:29+02:00:" \
        "\nMentioning OP##{work_package.id}\n\nSome commit message\n\n"
    end

    it "does not track a branch" do
      expect { process }.not_to change(Repositories::Branch, :count)
    end

    it "adds a comment to the work packages" do
      process
      expect(handler_instance).to have_received(:comment_on_referenced_work_packages).with(
        [work_package],
        gitlab_system_user,
        comment
      )
    end

    it "adds a commit" do
      expect { process }.to change(Repositories::Commit, :count).from(0).to(1)

      expect(Repositories::Commit.first).to have_attributes(
        provider:,
        sha: "a265d6b7bcf836b77ed9e32f824b231585c6a355",
        message: commit_message,
        author_name: "Some committer",
        author_email: "some_committer@example.com",
        external_project_id: "1",
        project_name: "Test",
        web_url: "http://c7e7cd2d54c3/openprojecttest/test/-/commit/a265d6b7bcf836b77ed9e32f824b231585c6a355",
        work_packages: [work_package]
      )
    end

    it "creates the pushing user" do
      expect { process }.to change(Repositories::User, :count).from(0).to(1)

      expect(Repositories::User.first).to have_attributes(
        provider:,
        external_id: "1",
        name: "Administrator",
        username: "root"
      )
    end

    context "when no commit message is given in the payload" do
      before do
        payload["commits"][0]["message"] = nil
      end

      let(:comment) do
        "**Pushed in main:** [Administrator]" \
          "(https://www.gravatar.com/avatar/65a222b844ced567fe0ed2594c0b4abdf62efa1322a385c919c41e7bbc16d4fc?s=80&d=identicon) " \
          "pushed [a265d6b7](http://c7e7cd2d54c3/openprojecttest/test/-/commit/a265d6b7bcf836b77ed9e32f824b231585c6a355) " \
          "to [Test](http://c7e7cd2d54c3/openprojecttest/test) at 2024-07-22T11:18:29+02:00:\nMentioning OP##{work_package.id}\n"
      end

      it "does not raise (Bugfix)" do
        expect { process }.not_to raise_error
        expect(handler_instance).to have_received(:comment_on_referenced_work_packages).with(
          [work_package],
          gitlab_system_user,
          comment
        )
      end
    end
  end
end
