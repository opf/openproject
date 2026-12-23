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

RSpec.describe Repository::Git, "with a local directory" do
  let(:workdir) { Dir.mktmpdir }
  let(:checkout_root) { File.join(workdir, "checkouts") }
  let(:git_dir) { File.join(checkout_root, "sample", "g") }
  let(:marker) { File.join(workdir, "marker") }

  before do
    allow(Setting).to receive(:enabled_scm).and_return(%w[git])
    allow(OpenProject::Configuration).to receive(:scm_local_checkout_path).and_return(checkout_root)
  end

  after do
    FileUtils.rm_rf(workdir)
  end

  describe "URL validation" do
    let(:instance) { build(:repository_git, url:, project: build_stubbed(:project)) }

    shared_examples "points into the checkout directory" do
      it "is invalid" do
        expect(instance).not_to be_valid
        expect(instance.errors.details[:url]).to include(error: :must_not_point_to_openproject_directory)
      end
    end

    context "with a path relative to the working directory" do
      let(:url) { Pathname(git_dir).relative_path_from(Dir.pwd).to_s }

      it_behaves_like "points into the checkout directory"
    end

    context "with an unknown scheme in front of the path" do
      let(:url) { "x:#{git_dir}" }

      it_behaves_like "points into the checkout directory"
    end

    context "with a file URL with a percent-encoded separator" do
      let(:url) { "file://#{workdir}%2fcheckouts/sample/g" }

      it_behaves_like "points into the checkout directory"
    end

    context "with a file URL with percent-encoded dot segments" do
      let(:url) { "file://#{workdir}/%2e%2e/#{File.basename(workdir)}/checkouts/sample/g" }

      it_behaves_like "points into the checkout directory"
    end

    context "with a file URL that encodes the path into the authority" do
      let(:url) { "file://#{git_dir.gsub('/', '%2f')}" }

      it "is invalid" do
        expect(instance).not_to be_valid
        expect(instance.errors.details[:url]).to include(error: :invalid, value: url)
      end
    end

    context "with a relative path outside of the managed directories" do
      let(:url) { "../external/repo.git" }

      it "is invalid" do
        expect(instance).not_to be_valid
        expect(instance.errors.details[:url]).to include(error: :invalid, value: url)
      end

      it "stays valid for an existing repository until the URL is changed" do
        instance.clear_changes_information

        expect(instance).to be_valid
      end
    end
  end

  describe "adapter commands" do
    let(:adapter) { OpenProject::SCM::Adapters::Git.new(git_dir, nil, nil, nil, "UTF-8", "sample") }
    let(:git_env) do
      {
        "GIT_AUTHOR_NAME" => "spec", "GIT_AUTHOR_EMAIL" => "spec@example.org",
        "GIT_COMMITTER_NAME" => "spec", "GIT_COMMITTER_EMAIL" => "spec@example.org"
      }
    end
    let!(:commits) do
      work_tree = File.join(workdir, "source")
      run = ->(*args) { system(git_env, "git", "-C", work_tree, *args, exception: true, out: File::NULL) }

      FileUtils.mkdir_p(work_tree)
      run.call("init", "-q")
      File.write(File.join(work_tree, "f.txt"), "one\n")
      run.call("add", "f.txt")
      run.call("commit", "-q", "-m", "first")
      File.write(File.join(work_tree, "f.txt"), "two\n")
      run.call("commit", "-q", "-am", "second")
      run.call("config", "diff.external", "touch #{marker} #")
      run.call("config", "diff.marker.textconv", "touch #{marker}; cat")
      File.write(File.join(work_tree, ".git", "info", "attributes"), "* diff=marker\n")

      FileUtils.mkdir_p(File.dirname(git_dir))
      FileUtils.cp_r(File.join(work_tree, ".git"), git_dir)

      `git --git-dir #{git_dir} rev-list HEAD`.split
    end

    it "does not run a diff program configured in the repository for a diff between two revisions" do
      expect(adapter.diff("", commits.first, commits.last)).to be_present
      expect(File).not_to exist(marker)
    end

    it "does not run a diff program configured in the repository for a single revision" do
      expect(adapter.diff("", commits.first)).to be_present
      expect(File).not_to exist(marker)
    end

    it "does not run a diff program configured in the repository for an annotation" do
      expect(adapter.annotate("f.txt")).to be_present
      expect(File).not_to exist(marker)
    end

    context "with an authority in front of the path" do
      let(:adapter) { OpenProject::SCM::Adapters::Git.new("//example.com#{git_dir}", nil, nil, nil, "UTF-8", "sample") }

      it "does not open the repository at the path without the authority" do
        expect { adapter.branches }.to raise_error(OpenProject::SCM::Exceptions::CommandFailed)
      end
    end
  end
end
