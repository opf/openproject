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

RSpec.describe Import::JiraFetchUsersJob do
  let(:job) { described_class.new }
  let(:jira_client) { instance_double(Import::JiraClient) }
  let(:user_keys) { Set.new }

  describe "#perform" do
    include_context "with jira project import data"

    let(:jira_issue_payload) { JSON.parse(Rails.root.join("spec/fixtures/import/jira/issue.json").read) }
    let(:jira_client) { instance_double(Import::JiraClient) }

    context "when an issue has watchers" do
      before do
        payload = jira_issue_payload.merge("watchers" => [{ "key" => "JIRAUSER666" }, { "key" => "JIRAUSER123" }])
        create(:jira_issue, jira_import:, origin_id: "10405", jira_project:, payload:)

        payload = jira_issue_payload.merge("watchers" => [{ "key" => "JIRAUSER666" }, { "key" => "JIRAUSER69" }])
        create(:jira_issue, jira_import:, origin_id: "10406", jira_project:, payload:)

        create(:jira_issue, jira_import:, origin_id: "10407", jira_project:, payload: jira_issue_payload)

        allow(Import::JiraClient).to receive(:new).and_return(jira_client)
        allow(jira_client).to receive(:user_by_key)
      end

      it "retrieves additional userdata and creates import users for the authors and watchers" do
        author_keys = %w[JIRAUSER10000 JIRAUSER10102]
        watcher_keys = %w[JIRAUSER666 JIRAUSER123 JIRAUSER69]
        expect { described_class.new(jira_import.id).perform_now }.to change(Import::JiraUser, :count).by(5)

        (author_keys + watcher_keys).each { |key| expect(jira_client).to have_received(:user_by_key).with(key:).once }
        expect(Import::JiraUser.pluck(:origin_id)).to contain_exactly(*author_keys, *watcher_keys)
      end
    end
  end

  describe "#collect_attachment_user_keys" do
    it "adds the author key of every attachment" do
      payload = {
        "attachment" => [
          { "filename" => "a.png", "author" => { "key" => "JIRAUSER100" } },
          { "filename" => "b.png", "author" => { "key" => "JIRAUSER200" } }
        ]
      }

      job.send(:collect_attachment_user_keys, user_keys, payload)
      expect(user_keys).to contain_exactly("JIRAUSER100", "JIRAUSER200")
    end

    it "does not add duplicates" do
      payload = {
        "attachment" => [
          { "filename" => "a.png", "author" => { "key" => "JIRAUSER100" } },
          { "filename" => "b.png", "author" => { "key" => "JIRAUSER100" } }
        ]
      }

      job.send(:collect_attachment_user_keys, user_keys, payload)
      expect(user_keys).to contain_exactly("JIRAUSER100")
    end

    it "skips attachments without an author" do
      payload = {
        "attachment" => [
          { "filename" => "a.png" },
          { "filename" => "b.png", "author" => nil },
          { "filename" => "c.png", "author" => { "key" => nil } },
          { "filename" => "d.png", "author" => { "key" => "JIRAUSER100" } }
        ]
      }

      job.send(:collect_attachment_user_keys, user_keys, payload)
      expect(user_keys).to contain_exactly("JIRAUSER100")
    end

    it "handles issues without attachments" do
      expect { job.send(:collect_attachment_user_keys, user_keys, {}) }.not_to raise_error
      expect(user_keys).to be_empty
    end
  end

  describe "#collect_worklog_user_keys" do
    it "adds the author key of every worklog" do
      payload = {
        "worklog" => {
          "worklogs" => [
            { "id" => "1", "author" => { "key" => "JIRAUSER100" } },
            { "id" => "2", "author" => { "key" => "JIRAUSER200" } },
            { "id" => "3", "author" => { "key" => "JIRAUSER100" } }
          ]
        }
      }

      job.send(:collect_worklog_user_keys, user_keys, payload)
      expect(user_keys).to contain_exactly("JIRAUSER100", "JIRAUSER200")
    end

    it "skips worklogs without an author" do
      payload = { "worklog" => { "worklogs" => [{ "id" => "1" }, { "id" => "2", "author" => { "key" => nil } }] } }

      job.send(:collect_worklog_user_keys, user_keys, payload)
      expect(user_keys).to be_empty
    end

    it "handles issues without worklogs" do
      expect { job.send(:collect_worklog_user_keys, user_keys, {}) }.not_to raise_error
      expect(user_keys).to be_empty
    end
  end

  describe "#collect_user_keys_from_issue" do
    let(:mention_usernames) { Set.new }
    let(:issue) do
      instance_double(Import::JiraIssue, payload: {
                        "fields" => {
                          "description" => "no mentions here",
                          "creator" => { "key" => "JIRAUSER_CREATOR" },
                          "reporter" => { "key" => "JIRAUSER_REPORTER" },
                          "assignee" => { "key" => "JIRAUSER_ASSIGNEE" },
                          "comment" => {
                            "comments" => [{ "author" => { "key" => "JIRAUSER_COMMENTER" }, "body" => "a comment" }]
                          },
                          "attachment" => [
                            { "filename" => "a.png", "author" => { "key" => "JIRAUSER_UPLOADER" } }
                          ],
                          "worklog" => {
                            "worklogs" => [{ "id" => "1", "author" => { "key" => "JIRAUSER_WORKER" } }]
                          }
                        },
                        "changelog" => {
                          "histories" => [{ "author" => { "key" => "JIRAUSER_EDITOR" }, "items" => [] }]
                        }
                      })
    end

    it "collects attachment and worklog authors alongside the other involved users" do
      job.send(:collect_user_keys_from_issue, user_keys, mention_usernames, issue)

      expect(user_keys).to include("JIRAUSER_UPLOADER")
      expect(user_keys).to contain_exactly(
        "JIRAUSER_CREATOR",
        "JIRAUSER_REPORTER",
        "JIRAUSER_ASSIGNEE",
        "JIRAUSER_COMMENTER",
        "JIRAUSER_UPLOADER",
        "JIRAUSER_WORKER",
        "JIRAUSER_EDITOR"
      )
    end

    context "with mentions in the migrated wiki markup fields" do
      let(:issue) do
        instance_double(Import::JiraIssue, payload: {
                          "fields" => {
                            "description" => "ping [~jdoe]",
                            "environment" => "staging, maintained by [~asmith]",
                            "comment" => { "comments" => [{ "author" => { "key" => "JIRAUSER_COMMENTER" },
                                                            "body" => "and [~bob]" }] }
                          }
                        })
      end

      it "collects the mentioned usernames from the description, the environment and the comments" do
        job.send(:collect_user_keys_from_issue, user_keys, mention_usernames, issue)

        expect(mention_usernames).to contain_exactly("jdoe", "asmith", "bob")
      end
    end
  end

  describe "#collect_markup_mentions" do
    let(:mention_usernames) { Set.new }

    def mentions_in(markup)
      job.send(:collect_markup_mentions, markup, mention_usernames)
      mention_usernames
    end

    it "collects a mention from a paragraph" do
      expect(mentions_in("hello [~jdoe]")).to contain_exactly("jdoe")
    end

    it "collects mentions from header and data cells of a table" do
      expect(mentions_in("||[~alice]||B||\n|[~bob]|2|")).to contain_exactly("alice", "bob")
    end

    it "collects a mention from a headerless table" do
      expect(mentions_in("|[~jdoe]|2|")).to contain_exactly("jdoe")
    end

    it "collects a mention nested in markup inside a cell" do
      expect(mentions_in("|*see [~jdoe]*|b|")).to contain_exactly("jdoe")
    end

    it "collects mentions from every line of a multi-line quote" do
      expect(mentions_in("{quote}\n[~alice]\nand [~bob]\n{quote}")).to contain_exactly("alice", "bob")
    end

    it "collects a mention nested in markup inside a quote" do
      expect(mentions_in("{quote}\n*see [~jdoe]*\n{quote}")).to contain_exactly("jdoe")
    end

    it "collects a mention from a panel body" do
      expect(mentions_in("{panel:title=T}\n[~jdoe]\n{panel}")).to contain_exactly("jdoe")
    end

    it "collects a mention from a panel inside a table cell" do
      expect(mentions_in("|{panel}[~jdoe]{panel}|b|")).to contain_exactly("jdoe")
    end
  end

  describe "#collect_component_lead_user_keys" do
    include_context "with jira project import data"

    context "when component has assigneeType COMPONENT_LEAD with a lead" do
      let!(:jira_component) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10100",
               payload: {
                 "id" => "10100",
                 "name" => "Backend",
                 "assigneeType" => "COMPONENT_LEAD",
                 "lead" => { "key" => "JIRAUSER_LEAD", "name" => "Component Lead" }
               })
      end

      it "adds the component lead user key" do
        job.send(:collect_component_lead_user_keys, user_keys, jira_import)
        expect(user_keys).to contain_exactly("JIRAUSER_LEAD")
      end
    end

    context "when component has assigneeType PROJECT_LEAD" do
      let!(:jira_component) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10100",
               payload: {
                 "id" => "10100",
                 "name" => "Backend",
                 "assigneeType" => "PROJECT_LEAD",
                 "assignee" => { "key" => "JIRAUSER_PROJECT_LEAD" }
               })
      end

      it "does not add any user key" do
        job.send(:collect_component_lead_user_keys, user_keys, jira_import)
        expect(user_keys).to be_empty
      end
    end

    context "when component has assigneeType PROJECT_DEFAULT with a lead" do
      let!(:jira_component) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10100",
               payload: {
                 "id" => "10100",
                 "name" => "Backend",
                 "assigneeType" => "PROJECT_DEFAULT",
                 "lead" => { "key" => "JIRAUSER_LEAD" },
                 "assignee" => { "key" => "JIRAUSER_DEFAULT" }
               })
      end

      it "does not add any user key (lead is ignored for PROJECT_DEFAULT)" do
        job.send(:collect_component_lead_user_keys, user_keys, jira_import)
        expect(user_keys).to be_empty
      end
    end

    context "when component has assigneeType UNASSIGNED" do
      let!(:jira_component) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10100",
               payload: {
                 "id" => "10100",
                 "name" => "Backend",
                 "assigneeType" => "UNASSIGNED"
               })
      end

      it "does not add any user key" do
        job.send(:collect_component_lead_user_keys, user_keys, jira_import)
        expect(user_keys).to be_empty
      end
    end

    context "when component has no assigneeType" do
      let!(:jira_component) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10100",
               payload: { "id" => "10100", "name" => "Backend" })
      end

      it "does not add any user key" do
        job.send(:collect_component_lead_user_keys, user_keys, jira_import)
        expect(user_keys).to be_empty
      end
    end

    context "when multiple components have COMPONENT_LEAD assigneeType" do
      let!(:jira_component1) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10100",
               payload: {
                 "id" => "10100",
                 "name" => "Backend",
                 "assigneeType" => "COMPONENT_LEAD",
                 "lead" => { "key" => "JIRAUSER_LEAD1" }
               })
      end

      let!(:jira_component2) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10101",
               payload: {
                 "id" => "10101",
                 "name" => "Frontend",
                 "assigneeType" => "COMPONENT_LEAD",
                 "lead" => { "key" => "JIRAUSER_LEAD2" }
               })
      end

      let!(:jira_component3) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10102",
               payload: {
                 "id" => "10102",
                 "name" => "API",
                 "assigneeType" => "PROJECT_LEAD"
               })
      end

      it "adds all COMPONENT_LEAD user keys" do
        job.send(:collect_component_lead_user_keys, user_keys, jira_import)
        expect(user_keys).to contain_exactly("JIRAUSER_LEAD1", "JIRAUSER_LEAD2")
      end
    end
  end

  describe "#resolve_mention_user_keys" do
    context "when all mentioned users exist" do
      before do
        allow(jira_client).to receive(:user_by_username).with(username: "alice").and_return({ "key" => "JIRAUSER100" })
        allow(jira_client).to receive(:user_by_username).with(username: "bob").and_return({ "key" => "JIRAUSER200" })
      end

      it "adds all user keys" do
        job.send(:resolve_mention_user_keys, %w[alice bob], user_keys, jira_client)
        expect(user_keys).to contain_exactly("JIRAUSER100", "JIRAUSER200")
      end
    end

    context "when a mentioned user does not exist in Jira" do
      let(:api_error) { Import::JiraClient::ApiError.new("User not found", status: 404, response_body: "", response_headers: {}) }

      before do
        allow(jira_client).to receive(:user_by_username).with(username: "alice").and_return({ "key" => "JIRAUSER100" })
        allow(jira_client).to receive(:user_by_username).with(username: "ghost").and_raise(api_error)
      end

      it "does not raise an error" do
        expect { job.send(:resolve_mention_user_keys, %w[alice ghost], user_keys, jira_client) }.not_to raise_error
      end

      it "skips the missing user and still adds the existing one" do
        job.send(:resolve_mention_user_keys, %w[alice ghost], user_keys, jira_client)
        expect(user_keys).to contain_exactly("JIRAUSER100")
      end

      it "logs a warning" do
        allow(Rails.logger).to receive(:warn)
        job.send(:resolve_mention_user_keys, %w[alice ghost], user_keys, jira_client)
        expect(Rails.logger).to have_received(:warn).with(a_string_including("ghost"))
      end
    end

    context "when resolving a mentioned user fails with a non-404 error" do
      let(:api_error) { Import::JiraClient::ApiError.new("Boom", status: 500, response_body: "", response_headers: {}) }

      before do
        allow(jira_client).to receive(:user_by_username).with(username: "alice").and_raise(api_error)
      end

      it "raises an error" do
        expect { job.send(:resolve_mention_user_keys, %w[alice], user_keys, jira_client) }
          .to raise_error(/Could not resolve mentioned user 'alice': Boom/)
      end
    end
  end
end
