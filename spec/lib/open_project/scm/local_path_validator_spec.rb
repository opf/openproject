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

RSpec.describe OpenProject::SCM::LocalPathValidator do
  let(:checkout_root)    { "/srv/openproject/repositories" }
  let(:managed_git_root) { "/srv/openproject/git" }
  let(:managed_svn_root) { "/srv/openproject/svn" }
  let(:attachments_root) { Pathname("/srv/openproject/files") }

  before do
    allow(OpenProject::Configuration).to receive_messages(scm_local_checkout_path: checkout_root,
                                                          attachments_storage_path: attachments_root)
    allow(Repository::Git).to receive(:managed_root).and_return(managed_git_root)
    allow(Repository::Subversion).to receive(:managed_root).and_return(managed_svn_root)
  end

  describe ".local_path" do
    subject { described_class.local_path(value) }

    context "with a simple absolute path" do
      let(:value) { "/srv/openproject/git/myproject.git" }

      it { is_expected.to eq("/srv/openproject/git/myproject.git") }
    end

    context "with a standard file:// URL" do
      let(:value) { "file:///srv/openproject/git/myproject.git" }

      it { is_expected.to eq("/srv/openproject/git/myproject.git") }
    end

    context "with a file:// URL with localhost authority" do
      let(:value) { "file://localhost/srv/openproject/git/myproject.git" }

      it { is_expected.to eq("/srv/openproject/git/myproject.git") }
    end

    context "with a percent-encoded file:// URL" do
      let(:value) { "file:///srv/openproject%2fgit/%2e%2e/git/myproject.git" }

      it { is_expected.to eq("/srv/openproject/git/myproject.git") }
    end

    context "with a percent-encoded bare path" do
      let(:value) { "/srv/openproject%2fgit/myproject.git" }

      it "keeps the encoding, as Git opens the path literally" do
        expect(subject).to eq("/srv/openproject%2fgit/myproject.git")
      end
    end

    context "with triple-slash bare path (///path)" do
      let(:value) { "///srv/openproject/git/myproject.git" }

      it "normalizes to a single leading slash" do
        expect(subject).to eq("/srv/openproject/git/myproject.git")
      end
    end

    context "with double-slash bare path (//path)" do
      let(:value) { "//srv/openproject/git/myproject.git" }

      it "normalizes to a single leading slash" do
        expect(subject).to eq("/srv/openproject/git/myproject.git")
      end
    end

    context "with file URL containing quadruple slashes (file:////path)" do
      let(:value) { "file:////srv/openproject/git/myproject.git" }

      it "normalizes to a single leading slash" do
        expect(subject).to eq("/srv/openproject/git/myproject.git")
      end
    end

    context "with dot-dot path segments" do
      let(:value) { "/srv/openproject/git/../git/myproject.git" }

      it "resolves the traversal" do
        expect(subject).to eq("/srv/openproject/git/myproject.git")
      end
    end

    context "with an http URL" do
      let(:value) { "https://github.com/example/repo.git" }

      it { is_expected.to be_nil }
    end

    context "with a git protocol URL" do
      let(:value) { "git://github.com/example/repo.git" }

      it { is_expected.to be_nil }
    end

    context "with a relative path" do
      let(:value) { "relative/path/repo.git" }

      it { is_expected.to eq(File.join(Dir.pwd, "relative/path/repo.git")) }
    end

    context "with an unknown scheme" do
      let(:value) { "x:/srv/openproject/git/myproject.git" }

      it { is_expected.to eq("/srv/openproject/git/myproject.git") }
    end

    context "with an svn tunnel URL" do
      let(:value) { "svn+ssh://svn.example.org/srv/openproject/svn/myproject" }

      it { is_expected.to be_nil }
    end

    context "with a blank value" do
      let(:value) { "" }

      it { is_expected.to be_nil }
    end
  end

  describe ".points_to_openproject_directory?" do
    subject { described_class.points_to_openproject_directory?(value) }

    shared_examples "flagged as forbidden" do
      it { is_expected.to be true }
    end

    shared_examples "allowed through" do
      it { is_expected.to be false }
    end

    context "with plain absolute path inside git managed root" do
      let(:value) { "#{managed_git_root}/other-project.git" }

      it_behaves_like "flagged as forbidden"
    end

    context "with plain absolute path inside checkout root" do
      let(:value) { "#{checkout_root}/other-project" }

      it_behaves_like "flagged as forbidden"
    end

    context "with plain absolute path inside svn managed root" do
      let(:value) { "#{managed_svn_root}/other-project" }

      it_behaves_like "flagged as forbidden"
    end

    context "with plain absolute path inside the attachments storage" do
      let(:value) { "#{attachments_root}/attachment/file/42/gitfile.txt" }

      it_behaves_like "flagged as forbidden"
    end

    context "with file:// URL inside the attachments storage" do
      let(:value) { "file://#{attachments_root}/attachment/file/42/gitfile.txt" }

      it_behaves_like "flagged as forbidden"
    end

    context "with an empty attachments storage directory" do
      let(:tmpdir) { Dir.mktmpdir }
      let(:attachments_root) { Pathname(tmpdir) }
      let(:value) { File.join(tmpdir, "attachment/file/1/gitfile.txt") }

      after do
        FileUtils.rm_rf(tmpdir)
      end

      it_behaves_like "flagged as forbidden"
    end

    context "with standard file:// URL inside managed root" do
      let(:value) { "file://#{managed_git_root}/other-project.git" }

      it_behaves_like "flagged as forbidden"
    end

    context "with file:// URL with a percent-encoded separator inside managed root" do
      let(:value) { "file://#{managed_git_root.sub(%r{/git\z}, '%2fgit')}/other-project.git" }

      it_behaves_like "flagged as forbidden"
    end

    context "with file:// URL with percent-encoded dot segments resolving into managed root" do
      let(:value) { "file:///external/%2e%2e#{managed_git_root}/other-project.git" }

      it_behaves_like "flagged as forbidden"
    end

    # Bypass A: triple-slash bare path (URI::Error rescue path)
    context "with triple-slash path (///path) inside managed root" do
      let(:value) { "///#{managed_git_root.delete_prefix('/')}/other-project.git" }

      it_behaves_like "flagged as forbidden"
    end

    # Bypass B: double-slash bare path (// survives File.expand_path on POSIX)
    context "with double-slash path (//path) inside managed root" do
      let(:value) { "//#{managed_git_root.delete_prefix('/')}/other-project.git" }

      it_behaves_like "flagged as forbidden"
    end

    # Bypass B/C: file URL with quadruple slashes (parsed.path starts with //)
    context "with file URL with quadruple slashes (file:////path) inside managed root" do
      let(:value) { "file:////#{managed_git_root.delete_prefix('/')}/other-project.git" }

      it_behaves_like "flagged as forbidden"
    end

    context "with file URL with localhost authority inside managed root" do
      let(:value) { "file://localhost#{managed_git_root}/other-project.git" }

      it_behaves_like "flagged as forbidden"
    end

    context "with path with dot-dot traversal resolving into managed root" do
      let(:value) { "/external/../#{managed_git_root.delete_prefix('/')}/other-project.git" }

      it_behaves_like "flagged as forbidden"
    end

    context "with external bare git repository" do
      let(:value) { "/srv/external/repos/myrepo.git" }

      it_behaves_like "allowed through"
    end

    context "with https remote URL" do
      let(:value) { "https://github.com/example/repo.git" }

      it_behaves_like "allowed through"
    end

    context "with path that only shares a prefix with managed root" do
      let(:value) { "#{managed_git_root}-extra/repo.git" }

      it_behaves_like "allowed through"
    end

    context "with a relative path resolving into the checkout root" do
      let(:checkout_root) { File.join(Dir.pwd, "repositories") }
      let(:value) { "repositories/other-project/g" }

      it_behaves_like "flagged as forbidden"
    end

    context "with an unknown scheme in front of a managed path" do
      let(:value) { "x:#{managed_git_root}/other-project.git" }

      it_behaves_like "flagged as forbidden"
    end

    context "with a path through a symlink to the managed root" do
      let(:tmpdir) { Dir.mktmpdir }
      let(:managed_git_root) { File.join(tmpdir, "git") }
      let(:value) { File.join(tmpdir, "link", "other-project.git") }

      before do
        FileUtils.mkdir_p(managed_git_root)
        File.symlink(managed_git_root, File.join(tmpdir, "link"))
      end

      after do
        FileUtils.rm_rf(tmpdir)
      end

      it_behaves_like "flagged as forbidden"
    end

    context "when blank value" do
      let(:value) { nil }

      it_behaves_like "allowed through"
    end
  end

  describe ".outside_allowed_roots?" do
    subject { described_class.outside_allowed_roots?(value, allowed_roots) }

    let(:allowed_roots) { ["/srv/external"] }

    context "with a path inside an allowed root" do
      let(:value) { "/srv/external/repo.git" }

      it { is_expected.to be false }
    end

    context "with a path outside of the allowed roots" do
      let(:value) { "/srv/other/repo.git" }

      it { is_expected.to be true }
    end

    context "with a file URL inside an allowed root" do
      let(:value) { "file:///srv/external/repo.git" }

      it { is_expected.to be false }
    end

    context "with a file URL that encodes the path into the authority" do
      let(:value) { "file://%2fsrv%2fexternal%2frepo.git" }

      it { is_expected.to be true }
    end

    context "with a path no local path can be derived from" do
      let(:value) { "~no-such-user/repo.git" }

      it { is_expected.to be true }
    end

    context "with a file URL whose percent-encoded dot segments leave the allowed roots" do
      let(:value) { "file:///srv/external/%2e%2e/%2e%2e/app/repositories/victim" }

      it "is outside" do
        pending "file URLs are only percent-decoded once the 18.0 path validation fix is merged forward"

        expect(subject).to be true
      end
    end

    %w[
      https://git.example.org/repo.git
      git://git.example.org/repo.git
      svn://svn.example.org/repo
      svn+ssh://svn.example.org/repo
    ].each do |remote_url|
      context "with the remote URL #{remote_url} and no allowed roots" do
        let(:value) { remote_url }
        let(:allowed_roots) { [] }

        it { is_expected.to be false }
      end
    end

    context "with a blank value" do
      let(:value) { nil }

      it { is_expected.to be false }
    end
  end
end
