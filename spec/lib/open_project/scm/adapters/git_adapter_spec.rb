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
require "fileutils"
require "tmpdir"

RSpec.describe OpenProject::SCM::Adapters::Git do
  shared_examples "git adapter specs" do
    let(:protocol) { "" }
    let(:url) { protocol + Rails.root.join("/tmp/does/not/exist.git").to_s }
    let(:config) { {} }
    let(:encoding) { nil }
    let(:adapter) do
      OpenProject::SCM::Adapters::Git.new(
        url,
        nil,
        nil,
        nil,
        encoding,
        "test-identifier"
      )
    end

    repos_dir = Dir.mktmpdir

    before do
      allow(adapter.class).to receive(:config).and_return(config)

      allow(OpenProject::Configuration)
        .to receive(:scm_local_checkout_path)
        .and_return(repos_dir)
    end

    describe "client information" do
      it "sets the Git client command" do
        expect(adapter.client_command).to eq("git")
      end

      context "with client command from config" do
        let(:config) { { client_command: "/usr/local/bin/git" } }

        it "overrides the Git client command from config" do
          expect(adapter.client_command).to eq("/usr/local/bin/git")
        end
      end

      shared_examples "correct client version" do |git_string, expected_version|
        it "sets the correct client version" do
          expect(adapter)
            .to receive(:scm_version_from_command_line)
                  .and_return(git_string)

          expect(adapter.client_version).to eq(expected_version)
          expect(adapter.client_available).to be true
          expect(adapter.client_version_string).to eq(expected_version.join("."))
        end
      end

      it_behaves_like "correct client version", "git version 1.7.3.4\n", [1, 7, 3, 4]
      it_behaves_like "correct client version", "1.6.1\n1.7\n1.8", [1, 6, 1]
      it_behaves_like "correct client version", "1.6.2\r\n1.8.1\r\n1.9.1", [1, 6, 2]
    end

    describe "invalid repository" do
      describe ".check_availability!" do
        it "is not available" do
          expect(Dir.exist?(url)).to be false
          expect(adapter).not_to be_available
          expect { adapter.check_availability! }
            .to raise_error(OpenProject::SCM::Exceptions::SCMUnavailable)
        end

        it "raises a meaningful error if shell output fails" do
          expect { adapter.check_availability! }
            .to raise_error(OpenProject::SCM::Exceptions::SCMUnavailable)
        end
      end
    end

    describe "empty repository" do
      include_context "with tmpdir"
      let(:url) { tmpdir }

      before do
        adapter.initialize_bare_git
      end

      describe ".check_availability!" do
        shared_examples "check_availibility raises empty" do
          it do
            expect { adapter.check_availability! }
              .to raise_error(OpenProject::SCM::Exceptions::SCMEmpty)
          end
        end

        it_behaves_like "check_availibility raises empty"

        describe "Git version compatibility" do
          before do
            allow(Open3).to receive(:capture2e).and_return(output, nil)
          end

          context "older Git version" do
            let(:output) { "fatal: bad default revision 'HEAD'\n" }

            it_behaves_like "check_availibility raises empty"
          end

          context "new Git version" do
            let(:output) { "fatal: your current branch 'master' does not have any commits yet\n" }

            it_behaves_like "check_availibility raises empty"
          end
        end
      end
    end

    describe "local repository" do
      with_git_repository do |repo_dir|
        let(:url) { "#{protocol}#{repo_dir}" }

        before do
          # make sure the repository is available before even bothering
          # with the rest of the tests
          expect(adapter).to be_available
          expect { adapter.check_availability! }.not_to raise_error
        end

        it "reads the git version" do
          expect(adapter.client_version.length).to be >= 3
        end

        it "is a valid repository" do
          expect(Dir.exist?(repo_dir)).to be true

          out, process = Open3.capture2e("git", "--git-dir", repo_dir, "branch")
          expect(process.exitstatus).to eq(0)
          expect(out).to include("master")
        end

        it "is using checkout" do
          if protocol.blank?
            expect(adapter).not_to be_checkout
          else
            expect(adapter).to be_checkout
          end
        end

        it "is available" do
          expect(adapter).to be_available
          expect { adapter.check_availability! }.not_to raise_error
        end

        it "reads tags" do
          expect(adapter.tags).to match_array(%w[tag00.lightweight tag01.annotated])
        end

        describe ".branches" do
          it "shows the default branch" do
            expect(adapter.default_branch).to eq("master")
          end

          it "reads branches" do
            branches = %w[latin-1-path-encoding master test-latin-1 test_branch]
            expect(adapter.branches).to match_array(branches)
          end
        end

        describe ".info" do
          it "builds the info object" do
            info = adapter.info
            expect(info.root_url).to eq("#{protocol}#{repo_dir}")
            expect(info.lastrev.identifier).to eq("71e5c1d3dca6304805b143b9d0e6695fb3895ea4")
          end
        end

        describe ".lastrev" do
          let(:felix_hex) { "Felix Sch\xC3\xA4fer" }

          it "references the last revision for empty path" do
            lastrev = adapter.lastrev("", nil)
            expect(lastrev.identifier).to eq("71e5c1d3dca6304805b143b9d0e6695fb3895ea4")
          end

          it "references the last revision of the given path" do
            lastrev = adapter.lastrev("README", nil)
            expect(lastrev.identifier).to eq("4a07fe31bffcf2888791f3e6cbc9c4545cefe3e8")
            expect(lastrev.author).to eq("Adam Soltys <asoltys@gmail.com>")
            expect(lastrev.time).to eq("2009-06-24 07:27:38 +0200")

            # Even though that commit has a message, lastrev doesn't parse that deliberately
            expect(lastrev.message).to eq("")
            expect(lastrev.branch).to be_nil
            expect(lastrev.paths).to be_nil
          end

          it "references the last revision of the given path and identifier" do
            lastrev = adapter.lastrev("README", "4f26664364207fa8b1af9f8722647ab2d4ac5d43")
            expect(lastrev.scmid).to eq("4a07fe31bffcf2888791f3e6cbc9c4545cefe3e8")
            expect(lastrev.identifier).to eq("4a07fe31bffcf2888791f3e6cbc9c4545cefe3e8")
            expect(lastrev.author).to eq("Adam Soltys <asoltys@gmail.com>")
            expect(lastrev.time).to eq("2009-06-24 05:27:38")
          end

          it "works with spaces in filename" do
            lastrev = adapter.lastrev("filemane with spaces.txt",
                                      "ed5bb786bbda2dee66a2d50faf51429dbc043a7b")
            expect(lastrev.identifier).to eq("ed5bb786bbda2dee66a2d50faf51429dbc043a7b")
            expect(lastrev.scmid).to eq("ed5bb786bbda2dee66a2d50faf51429dbc043a7b")
            expect(lastrev.time).to eq("2010-09-18 19:59:46")
          end

          it "encodes strings correctly" do
            lastrev = adapter.lastrev("filemane with spaces.txt",
                                      "ed5bb786bbda2dee66a2d50faf51429dbc043a7b")
            expect(lastrev.author).to eq("Felix Schäfer <felix@fachschaften.org>")
            expect(lastrev.author).to eq("#{felix_hex} <felix@fachschaften.org>")
          end
        end

        describe ".revisions" do
          it "retrieves all revisions" do
            rev = adapter.revisions("", nil, nil, all: true)
            expect(rev.length).to eq(22)
          end

          it "retrieves the latest revision" do
            rev = adapter.revisions("", nil, nil, all: true)
            expect(rev.latest.identifier).to eq("71e5c1d3dca6304805b143b9d0e6695fb3895ea4")
            expect(rev.latest.format_identifier).to eq("71e5c1d3")
          end

          it "retrieves a certain revisions" do
            rev = adapter.revisions("", "899a15d^", "899a15d")
            expect(rev.length).to eq(1)
            expect(rev[0].identifier).to eq("899a15dba03a3b350b89c3f537e4bbe02a03cdc9")
            expect(rev[0].author).to eq("jsmith <jsmith@foo.bar>")
          end

          it "retrieves revisions in reverse" do
            rev = adapter.revisions("", nil, nil, all: true, reverse: true)
            expect(rev.length).to eq(22)
            expect(rev[0].identifier).to eq("7234cb2750b63f47bff735edc50a1c0a433c2518")
            expect(rev[20].identifier).to eq("1ca7f5ed374f3cb31a93ae5215c2e25cc6ec5127")
          end

          it "retrieves revisions in a specific time frame" do
            since = Time.gm(2010, 9, 30, 0, 0, 0)
            rev = adapter.revisions("", nil, nil, all: true, since:)
            expect(rev.length).to eq(7)
            expect(rev[0].identifier).to eq("71e5c1d3dca6304805b143b9d0e6695fb3895ea4")
            expect(rev[1].identifier).to eq("1ca7f5ed374f3cb31a93ae5215c2e25cc6ec5127")
            expect(rev[5].identifier).to eq("9a6f3b947d16f11b537363a60904d1b1d3bfcd2f")
            expect(rev[6].identifier).to eq("67e7792ce20ccae2e4bb73eed09bb397819c8834")
          end

          it "retrieves revisions in a specific time frame in reverse" do
            since = Time.gm(2010, 9, 30, 0, 0, 0)
            rev = adapter.revisions("", nil, nil, all: true, since:, reverse: true)
            expect(rev.length).to eq(7)
            expect(rev[0].identifier).to eq("67e7792ce20ccae2e4bb73eed09bb397819c8834")
            expect(rev[5].identifier).to eq("1ca7f5ed374f3cb31a93ae5215c2e25cc6ec5127")
            expect(rev[6].identifier).to eq("71e5c1d3dca6304805b143b9d0e6695fb3895ea4")
          end

          it "retrieves revisions by filename" do
            rev = adapter.revisions("filemane with spaces.txt", nil, nil, all: true)
            expect(rev.length).to eq(1)
            expect(rev[0].identifier).to eq("ed5bb786bbda2dee66a2d50faf51429dbc043a7b")
          end

          it "retrieves revisions with arbitrary whitespace" do
            file = " filename with a leading space.txt "
            rev = adapter.revisions(file, nil, nil, all: true)
            expect(rev.length).to eq(1)
            expect(rev[0].paths[0][:path]).to eq(file)
          end

          it "shows all paths of a revision" do
            rev = adapter.revisions("", "899a15d^", "899a15d")[0]
            expect(rev.paths.length).to eq(3)
            expect(rev.paths[0]).to eq(action: "M", path: "README")
            expect(rev.paths[1]).to eq(action: "A", path: "images/edit.png")
            expect(rev.paths[2]).to eq(action: "A", path: "sources/welcome_controller.rb")
          end
        end

        describe ".entries" do
          shared_examples "retrieve entries" do
            it "retrieves entries from an identifier" do
              entries = adapter.entries("", "83ca5fd")
              expect(entries.length).to eq(9)

              expect(entries[0].name).to eq("images")
              expect(entries[0].kind).to eq("dir")
              expect(entries[0].size).to be_nil
              expect(entries[0]).to be_dir
              expect(entries[0]).not_to be_file

              expect(entries[3]).to be_file
              expect(entries[3].size).to eq(56)
              expect(entries[3].name).to eq(" filename with a leading space.txt ")
            end

            it "has a related revision" do
              entries = adapter.entries("", "83ca5fd")
              rev = entries[0].lastrev
              expect(rev.identifier).to eq("deff712f05a90d96edbd70facc47d944be5897e3")
              expect(rev.author).to eq("Adam Soltys <asoltys@gmail.com>")

              rev = entries[3].lastrev
              expect(rev.identifier).to eq("83ca5fd546063a3c7dc2e568ba3355661a9e2b2c")
              expect(rev.author).to eq("Felix Schäfer <felix@fachschaften.org>")
            end

            it "can be retrieved by tag" do
              entries = adapter.entries(nil, "tag01.annotated")
              expect(entries.length).to eq(3)

              sources = entries[1]
              expect(sources.name).to eq("sources")
              expect(sources.path).to eq("sources")
              expect(sources).to be_dir

              readme = entries[2]
              expect(readme.name).to eq("README")
              expect(readme.path).to eq("README")
              expect(readme).to be_file
              expect(readme.size).to eq(27)
              expect(readme.lastrev.identifier).to eq("899a15dba03a3b350b89c3f537e4bbe02a03cdc9")
              expect(readme.lastrev.time).to eq(Time.gm(2007, 12, 14, 9, 24, 1))
            end

            it "can be retrieved by branch" do
              entries = adapter.entries(nil, "test_branch")
              expect(entries.length).to eq(4)
              sources = entries[1]
              expect(sources.name).to eq("sources")
              expect(sources.path).to eq("sources")
              expect(sources).to be_dir

              readme = entries[2]
              expect(readme.name).to eq("README")
              expect(readme.path).to eq("README")
              expect(readme).to be_file
              expect(readme.size).to eq(159)

              expect(readme.lastrev.identifier).to eq("713f4944648826f558cf548222f813dabe7cbb04")
              expect(readme.lastrev.time).to eq(Time.gm(2009, 6, 19, 4, 37, 23))
            end
          end

          describe "encoding" do
            let (:char1_hex) { (+"\xc3\x9c").force_encoding("UTF-8") }

            context "with default encoding" do
              it_behaves_like "retrieve entries"

              it "can retrieve directories containing entries encoded in latin-1" do
                entries = adapter.entries("latin-1-dir", "64f1f3e8")
                f1 = entries[1]

                expect(f1.name).to eq("test-\xDC-2.txt")
                expect(f1.path).to eq("latin-1-dir/test-\xDC-2.txt")
                expect(f1).to be_file
              end

              it "cannot retrieve files with latin-1 encoding in their path" do
                entries = adapter.entries("latin-1-dir", "64f1f3e8")
                latin1_path = entries[1].path

                expect { adapter.entries(latin1_path, "1ca7f5ed") }
                  .to raise_error(OpenProject::SCM::Exceptions::CommandFailed)
              end
            end

            context "with latin-1 encoding" do
              let (:encoding) { "ISO-8859-1" }

              it_behaves_like "retrieve entries"

              it "can be retrieved with latin-1 encoding" do
                entries = adapter.entries("latin-1-dir", "64f1f3e8")
                expect(entries.length).to eq(3)
                f1 = entries[1]

                expect(f1.name).to eq("test-#{char1_hex}-2.txt")
                expect(f1.path).to eq("latin-1-dir/test-#{char1_hex}-2.txt")
                expect(f1).to be_file
              end

              it "can be retrieved with latin-1 directories" do
                entries = adapter.entries("latin-1-dir/test-#{char1_hex}-subdir",
                                          "1ca7f5ed")
                expect(entries.length).to eq(3)
                f1 = entries[1]

                expect(f1).to be_file
                expect(f1.name).to eq("test-#{char1_hex}-2.txt")
                expect(f1.path).to eq("latin-1-dir/test-#{char1_hex}-subdir/test-#{char1_hex}-2.txt")
              end
            end
          end
        end

        describe ".annotate" do
          it "annotates a regular file" do
            annotate = adapter.annotate("sources/watchers_controller.rb")
            expect(annotate).to be_a(OpenProject::SCM::Adapters::Annotate)
            expect(annotate.lines.length).to eq(41)
            expect(annotate.lines[4].strip).to eq("# This program is free software; " \
                                                  "you can redistribute it and/or")
            expect(annotate.revisions[4].identifier).to eq("7234cb2750b63f47bff735edc50a1c0a433c2518")
            expect(annotate.revisions[4].author).to eq("jsmith")
          end

          it "annotates moved file" do
            annotate = adapter.annotate("renamed_test.txt")
            expect(annotate.lines.length).to eq(2)
            expect(annotate.content).to eq("This is a test\nLet's pretend I'm adding a new feature!")
            expect(annotate.lines).to contain_exactly("This is a test", "Let's pretend I'm adding a new feature!")

            expect(annotate.revisions.length).to eq(2)
            expect(annotate.revisions[0].identifier).to eq("fba357b886984ee71185ad2065e65fc0417d9b92")
            expect(annotate.revisions[1].identifier).to eq("7e61ac704deecde634b51e59daa8110435dcb3da")
          end

          it "annotates with identifier" do
            annotate = adapter.annotate("README", "HEAD~10")
            expect(annotate.lines.length).to eq(1)
            expect(annotate.empty?).to be false
            expect(annotate.content).to eq("Mercurial test repository\r")
            expect(annotate.revisions.length).to eq(1)
            expect(annotate.revisions[0].identifier).to eq("899a15dba03a3b350b89c3f537e4bbe02a03cdc9")
            expect(annotate.revisions[0].author).to eq("jsmith")
          end

          it "raises for an invalid path" do
            expect { adapter.annotate("does_not_exist.txt") }
              .to raise_error(OpenProject::SCM::Exceptions::CommandFailed)

            expect { adapter.annotate("/path/outside/repository") }
              .to raise_error(OpenProject::SCM::Exceptions::CommandFailed)
          end

          it "returns nil for binary path" do
            expect(adapter.annotate("images/edit.png")).to be_nil
          end

          # We should rethink the output of annotated files for these formats.
          it "also returns nil for UTF-16 encoded file" do
            expect(adapter.annotate("utf16.txt")).to be_nil
          end
        end

        describe ".cat" do
          it "outputs the given file" do
            out = adapter.cat("README")
            expect(out).to include("Git test repository")
          end

          it "raises an exception for an invalid file" do
            expect { adapter.cat("doesnotexiss") }
              .to raise_error(OpenProject::SCM::Exceptions::CommandFailed)
          end
        end

        describe ".diff" do
          it "provides a full diff of the last commit by default" do
            diff = adapter.diff("", "HEAD").map(&:chomp)
            expect(diff[0]).to eq("commit 71e5c1d3dca6304805b143b9d0e6695fb3895ea4")

            bare = "Author: Oliver G\xFCnther <mail@oliverguenther.de>"
            cloned = "Author: Oliver Günther <mail@oliverguenther.de>"

            # The strings returned by capture_out have escaped UTF-8 characters depending on
            # whether we are working on a cloned or bare repository. I don't know why.
            # It doesn't make a difference further down the road, though. So just check both.
            expect(diff[1] == bare || diff[1] == cloned).to be true
          end

          it "provides a negative diff" do
            diff = adapter.diff("", "HEAD~2", "HEAD~1").map(&:chomp)
            expect(diff.join("\n")).to include("-And this is a file")
          end

          it "provides the complete for the given range" do
            diff = adapter.diff("", "61b685f", "2f9c009").map(&:chomp)
            expect(diff[1]).to eq("index 6cbd30c..b94e68e 100644")
            expect(diff[10]).to eq("index 4eca635..9a541fe 100644")
          end

          it "provides the selected diff for the given range" do
            diff = adapter.diff("README", "61b685f", "2f9c009").map(&:chomp)
            expect(diff).to eq(<<~DIFF.split("\n"))
              diff --git a/README b/README
              index 6cbd30c..b94e68e 100644
              --- a/README
              +++ b/README
              @@ -1 +1,4 @@
               Mercurial test repository
              +
              +Mercurial is a distributed version control system. Mercurial is dedicated to speed and efficiency with a sane user interface.
              +It is written in Python.
            DIFF
          end

          it "does not parse options from rev" do
            tmpdir = Dir.mktmpdir("op-git-diff-")
            outfile = File.join(tmpdir, "openproject-options.txt")
            branch = "--output=#{outfile}"

            begin
              adapter.diff("", branch)
              expect(File.exist?(outfile)).to be(false)
            ensure
              FileUtils.remove_entry(tmpdir) if File.directory?(tmpdir)
            end
          end
        end
      end
    end
  end

  describe "#checkout_path" do
    let(:repos_dir) { Dir.mktmpdir }

    before do
      allow(OpenProject::Configuration)
        .to receive(:scm_local_checkout_path)
        .and_return(repos_dir)
    end

    after { FileUtils.remove_entry(repos_dir) }

    it "returns a path within the configured root for a normal identifier" do
      adapter = described_class.new("file:///some/repo.git", nil, nil, nil, nil, "my-project")
      expect(adapter.checkout_path.to_s).to eq(File.join(repos_dir, "my-project"))
    end

    it "raises ArgumentError when the identifier contains path traversal" do
      adapter = described_class.new("file:///some/repo.git", nil, nil, nil, nil, "../../etc")
      expect { adapter.checkout_path }.to raise_error(ArgumentError, /escapes the configured root/)
    end

    it "raises ArgumentError for an identifier that resolves to the root itself" do
      adapter = described_class.new("file:///some/repo.git", nil, nil, nil, nil, ".")
      expect { adapter.checkout_path }.to raise_error(ArgumentError, /escapes the configured root/)
    end
  end

  describe "remote checkout" do
    include_context "with tmpdir"

    let(:upstream) { File.join(tmpdir, "upstream.git") }
    let(:checkouts) { File.join(tmpdir, "checkouts") }
    let(:checkout_path) { File.join(checkouts, "remote-project") }
    let(:adapter) { described_class.new("file://#{upstream}", nil, nil, nil, nil, "remote-project") }
    let(:initial_commit) do
      blob, = Open3.capture2("git", "--git-dir", upstream, "hash-object", "-w", "--stdin", stdin_data: "one\n")
      tree, = Open3.capture2("git", "--git-dir", upstream, "mktree",
                             stdin_data: "100644 blob #{blob.strip}\tfile.txt\n")
      commit, = Open3.capture2("git", "--git-dir", upstream, "hash-object", "-w", "-t", "commit", "--stdin",
                               stdin_data: <<~COMMIT)
                                 tree #{tree.strip}
                                 author x <x@example.com> 0 +0000
                                 committer x <x@example.com> 0 +0000

                                 initial
                               COMMIT
      commit.strip
    end

    before do
      allow(OpenProject::Configuration).to receive(:scm_local_checkout_path).and_return(checkouts)

      system("git", "init", "--quiet", "--bare", "--initial-branch=master", upstream, exception: true)
      system("git", "--git-dir", upstream, "update-ref", "refs/heads/master", initial_commit, exception: true)
    end

    shared_examples "a usable bare checkout" do
      it "is bare" do
        expect(adapter).to be_bare
      end

      it "reads the repository" do
        expect(adapter.lastrev("", nil).identifier).to eq(initial_commit)
        expect(adapter.entries("", nil).map(&:name)).to contain_exactly("file.txt")
        expect(adapter.cat("file.txt")).to eq("one\n")
        expect(adapter.annotate("file.txt").lines).to eq(["one"])
      end

      it "picks up new commits and branches on refresh" do
        tree, = Open3.capture2("git", "--git-dir", upstream, "rev-parse", "master^{tree}")
        second_commit, = Open3.capture2("git", "--git-dir", upstream, "hash-object", "-w", "-t", "commit", "--stdin",
                                        stdin_data: <<~COMMIT)
                                          tree #{tree.strip}
                                          parent #{initial_commit}
                                          author x <x@example.com> 0 +0000
                                          committer x <x@example.com> 0 +0000

                                          second
                                        COMMIT
        system("git", "--git-dir", upstream, "update-ref", "refs/heads/master", second_commit.strip, exception: true)
        system("git", "--git-dir", upstream, "update-ref", "refs/heads/feature", initial_commit, exception: true)

        adapter.refresh_repository!

        expect(adapter.branches).to contain_exactly("master", "feature")
        expect(adapter.lastrev("", nil).identifier).to eq(second_commit.strip)
      end
    end

    context "when cloned freshly" do
      before do
        adapter.refresh_repository!
      end

      it_behaves_like "a usable bare checkout"

      it "keeps the repository directly in the checkout path" do
        expect(Dir.children(checkout_path)).to include("HEAD", "objects", "refs")
        expect(Dir.children(checkout_path)).not_to include(".git", "file.txt")
      end
    end

    context "when converted from a working tree checkout" do
      before do
        system("git", "clone", "--quiet", "file://#{upstream}", checkout_path, exception: true)
        File.write(File.join(checkout_path, ".git", "description"), "kept from the working tree checkout")
        File.write(File.join(checkout_path, "planted"), "")

        adapter.refresh_repository!
      end

      it_behaves_like "a usable bare checkout"

      it "keeps only the former git directory in the checkout path" do
        expect(Dir.children(checkout_path)).to contain_exactly(".git")
        expect(File.read(File.join(checkout_path, ".git", "description"))).to eq("kept from the working tree checkout")
      end

      it "drops the remote tracking refs of the working tree checkout" do
        remote_refs, = Open3.capture2("git", "-C", checkout_path, "for-each-ref", "refs/remotes")

        expect(remote_refs).to be_empty
      end
    end

    context "when resuming a conversion that was interrupted after removing the remote" do
      before do
        system("git", "clone", "--quiet", "file://#{upstream}", checkout_path, exception: true)
        system("git", "-C", checkout_path, "rm", "-r", "--quiet", ".", exception: true)
        system("git", "-C", checkout_path, "remote", "remove", "origin", exception: true)

        adapter.refresh_repository!
      end

      it_behaves_like "a usable bare checkout"
    end

    it "refreshes while holding a lock on the checkout path" do
      allow(OpenProject::Mutex).to receive(:with_advisory_lock).and_call_original

      adapter.refresh_repository!

      expect(OpenProject::Mutex).to have_received(:with_advisory_lock)
        .with(Repository, "scm_refresh_#{checkout_path}")
    end
  end

  describe "registered repository with a working tree" do
    include_context "with tmpdir"

    let(:source) { File.join(tmpdir, "source") }
    let(:checkouts) { File.join(tmpdir, "checkouts") }
    let(:adapter) { described_class.new(url, nil, nil, nil, nil, "local-project") }

    before do
      allow(OpenProject::Configuration).to receive(:scm_local_checkout_path).and_return(checkouts)

      system("git", "init", "--quiet", "--initial-branch=master", source, exception: true)
      File.write(File.join(source, "file.txt"), "one\n")
      system("git", "-C", source, "add", "file.txt", exception: true)
      system("git", "-C", source, "-c", "user.name=x", "-c", "user.email=x@example.com", "-c", "commit.gpgsign=false",
             "-c", "core.hooksPath=/dev/null", "commit", "--quiet", "-m", "initial", exception: true)
    end

    shared_examples "leaves the registered repository untouched" do
      it "keeps its working tree" do
        adapter.check_availability!
        adapter.lastrev("", nil)
        adapter.check_availability!

        expect(Dir.children(source)).to contain_exactly(".git", "file.txt")
        bare, = Open3.capture2("git", "-C", source, "rev-parse", "--is-bare-repository")
        expect(bare.strip).to eq("false")
      end
    end

    context "when registered by its path" do
      let(:url) { File.join(source, ".git") }

      it_behaves_like "leaves the registered repository untouched"

      it "does not clone it" do
        adapter.check_availability!

        expect(Dir).not_to exist(checkouts)
      end
    end

    context "when registered by a file:// URL" do
      let(:url) { "file://#{source}" }

      it_behaves_like "leaves the registered repository untouched"

      it "only makes the clone bare" do
        adapter.check_availability!

        expect(adapter).to be_bare
        expect(Dir.children(File.join(checkouts, "local-project"))).not_to include("file.txt", ".git")
      end
    end
  end

  describe "repository config that runs a program" do
    # CI mounts /tmp as noexec, which would stop git from running the program at all
    let(:tmpdir) { Dir.mktmpdir("git-config-program", Rails.root.join("tmp")) }
    let(:repo_dir) { File.join(tmpdir, "repo.git") }
    let(:program) { File.join(tmpdir, "program.sh") }
    let(:marker) { File.join(tmpdir, "executed") }
    let(:adapter) { described_class.new(repo_dir, nil, nil, nil, nil, "test-identifier") }

    after { FileUtils.remove_entry(tmpdir) }

    before do
      File.write(program, "#!/bin/sh\ntouch #{marker}\nexit 1\n")
      File.chmod(0o755, program)

      system("git", "init", "--quiet", "--bare", "--initial-branch=master", repo_dir, exception: true)
      first_blob, = Open3.capture2("git", "--git-dir", repo_dir, "hash-object", "-w", "--stdin",
                                   stdin_data: "one\n")
      second_blob, = Open3.capture2("git", "--git-dir", repo_dir, "hash-object", "-w", "--stdin",
                                    stdin_data: "one\ntwo\n")
      first_tree, = Open3.capture2("git", "--git-dir", repo_dir, "mktree",
                                   stdin_data: "100644 blob #{first_blob.strip}\tfile.txt\n")
      second_tree, = Open3.capture2("git", "--git-dir", repo_dir, "mktree",
                                    stdin_data: "100644 blob #{second_blob.strip}\tfile.txt\n")
      first_commit, = Open3.capture2("git", "--git-dir", repo_dir, "hash-object", "-w", "-t", "commit", "--stdin",
                                     stdin_data: <<~COMMIT)
                                       tree #{first_tree.strip}
                                       author x <x@example.com> 0 +0000
                                       committer x <x@example.com> 0 +0000

                                       first
                                     COMMIT
      signed_commit, = Open3.capture2("git", "--git-dir", repo_dir, "hash-object", "-w", "-t", "commit", "--stdin",
                                      stdin_data: <<~COMMIT)
                                        tree #{second_tree.strip}
                                        parent #{first_commit.strip}
                                        author x <x@example.com> 0 +0000
                                        committer x <x@example.com> 0 +0000
                                        gpgsig -----BEGIN PGP SIGNATURE-----
                                         AAAA
                                         -----END PGP SIGNATURE-----

                                        signed
                                      COMMIT
      system("git", "--git-dir", repo_dir, "update-ref", "refs/heads/master", signed_commit.strip, exception: true)
      promisor_commit, = Open3.capture2("git", "--git-dir", repo_dir, "hash-object", "-w", "-t", "commit", "--stdin",
                                        stdin_data: <<~COMMIT)
                                          tree 1111111111111111111111111111111111111111
                                          author x <x@example.com> 0 +0000
                                          committer x <x@example.com> 0 +0000

                                          missing tree
                                        COMMIT
      system("git", "--git-dir", repo_dir, "update-ref", "refs/heads/promisor", promisor_commit.strip, exception: true)

      File.write(File.join(repo_dir, "info", "attributes"), "* diff=probe\n")
      system("git", "--git-dir", repo_dir, "config", "core.repositoryformatversion", "1", exception: true)
      system("git", "--git-dir", repo_dir, "config", "log.showSignature", "true", exception: true)
      system("git", "--git-dir", repo_dir, "config", "gpg.program", program, exception: true)
      system("git", "--git-dir", repo_dir, "config", "diff.external", program, exception: true)
      system("git", "--git-dir", repo_dir, "config", "diff.probe.command", program, exception: true)
      system("git", "--git-dir", repo_dir, "config", "diff.probe.textconv", program, exception: true)
      system("git", "--git-dir", repo_dir, "config", "extensions.partialClone", "origin", exception: true)
      system("git", "--git-dir", repo_dir, "config", "remote.origin.promisor", "true", exception: true)
      system("git", "--git-dir", repo_dir, "config", "remote.origin.partialCloneFilter", "blob:none", exception: true)
      system("git", "--git-dir", repo_dir, "config", "remote.origin.url", "ext::#{program}", exception: true)
      system("git", "--git-dir", repo_dir, "config", "protocol.ext.allow", "always", exception: true)
    end

    it "is run by a plain git log through the signature check" do
      Open3.capture2e("git", "--git-dir", repo_dir, "log", "-1")

      expect(File).to exist(marker)
    end

    it "is run by a plain git diff through the diff driver" do
      Open3.capture2e("git", "--git-dir", repo_dir, "-c", "log.showSignature=false", "diff", "master~1", "master")

      expect(File).to exist(marker)
    end

    it "is run by a plain git log with patches through the textconv driver" do
      Open3.capture2e("git", "--git-dir", repo_dir, "-c", "log.showSignature=false", "log", "-p", "--no-ext-diff", "-1")

      expect(File).to exist(marker)
    end

    it "is run by a plain git log through a lazy promisor fetch" do
      Open3.capture2e("git", "--git-dir", repo_dir, "-c", "log.showSignature=false", "log", "--raw", "promisor")

      expect(File).to exist(marker)
    end

    it "is not run when the adapter reads history" do
      adapter.info
      adapter.lastrev("", nil)
      adapter.revisions("", nil, nil)

      expect(File).not_to exist(marker)
    end

    it "does not fetch missing objects when the adapter reads history" do
      expect { adapter.revisions("", nil, "promisor") }
        .to raise_error(OpenProject::SCM::Exceptions::CommandFailed)

      expect(File).not_to exist(marker)
    end

    it "is not run when the adapter reads files" do
      adapter.entries("", "master")
      adapter.cat("file.txt", "master")
      adapter.annotate("file.txt", "master")

      expect(File).not_to exist(marker)
    end

    it "is not run when the adapter builds diffs" do
      adapter.diff("file.txt", "master")
      adapter.diff("file.txt", "master", "master~1")

      expect(File).not_to exist(marker)
    end

    it "passes the config overrides to git" do
      allow(Open3).to receive(:capture3).and_call_original

      adapter.lastrev("", nil)

      expect(Open3).to have_received(:capture3)
        .with(
          hash_including("GIT_ALLOW_PROTOCOL" => "", "GIT_NO_LAZY_FETCH" => "1"),
          "git", "--git-dir", repo_dir, "-c", "log.showSignature=false", "-c", "core.fsmonitor=false", any_args
        )
    end
  end

  context "with a local repository" do
    it_behaves_like "git adapter specs"
  end

  context "with a remote repository" do
    it_behaves_like "git adapter specs" do
      let(:protocol) { "file://" } # make it remote by using a protocol
    end
  end
end
