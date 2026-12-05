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

RSpec.describe Import::JiraFetchEpicChildrenJob do
  let(:jira) { create(:jira) }
  let(:author) { create(:user) }
  let(:jira_import) { create(:jira_import, jira:, author:) }
  let!(:jira_project) do
    create(:jira_project, jira_import:, origin_id: "10000", payload: { "id" => "10000", "key" => "DEMO", "name" => "Demo" })
  end
  let(:jira_client) { instance_double(Import::JiraClient) }

  def epic_issue(id, key)
    create(:jira_issue,
           jira_import:,
           jira_project:,
           origin_id: id.to_s,
           payload: {
             "id" => id.to_s,
             "key" => key,
             "fields" => {
               "issuetype" => { "id" => "10000", "name" => "Epic" },
               "summary" => "Epic #{key}"
             }
           })
  end

  def child_issue_response(id, key)
    { "id" => id.to_s, "key" => key, "fields" => { "summary" => "Child #{key}" } }
  end

  def epic_issues_pages(*issues_per_page)
    start_at = 0
    issues_per_page.map do |issues|
      response = { "issues" => issues, "total" => issues_per_page.flatten.size }
      start_at += issues.size
      [issues, response, start_at]
    end.each
  end

  before do
    allow(Import::JiraClient).to receive(:new).and_return(jira_client)
  end

  describe "#perform" do
    subject(:perform) { described_class.perform_now(jira_import.id) }

    context "with epics having children" do
      let!(:epic) { epic_issue(100, "DEMO-1") }

      it "fetches children for each epic" do
        allow(jira_client).to receive(:epic_issue_pages).with("DEMO-1")
          .and_return(epic_issues_pages([child_issue_response(200, "DEMO-2"), child_issue_response(201, "DEMO-3")]))

        perform

        epic.reload
        expect(epic.payload["epicChildIds"]).to eq(%w[200 201])
      end

      it "handles paginated responses" do
        allow(jira_client).to receive(:epic_issue_pages).with("DEMO-1")
          .and_return(epic_issues_pages(
                        [child_issue_response(200, "DEMO-2")],
                        [child_issue_response(201, "DEMO-3")]
                      ))

        perform

        epic.reload
        expect(epic.payload["epicChildIds"]).to eq(%w[200 201])
      end

      it "handles epic with no children" do
        allow(jira_client).to receive(:epic_issue_pages).with("DEMO-1")
          .and_return(epic_issues_pages([]))

        perform

        epic.reload
        expect(epic.payload["epicChildIds"]).to eq([])
      end
    end

    context "with multiple epics" do
      let!(:epic1) { epic_issue(100, "DEMO-1") }
      let!(:epic2) { epic_issue(101, "DEMO-5") }

      it "fetches children for all epics" do
        allow(jira_client).to receive(:epic_issue_pages).with("DEMO-1")
          .and_return(epic_issues_pages([child_issue_response(200, "DEMO-2")]))
        allow(jira_client).to receive(:epic_issue_pages).with("DEMO-5")
          .and_return(epic_issues_pages([child_issue_response(300, "DEMO-6"), child_issue_response(301, "DEMO-7")]))

        perform

        epic1.reload
        epic2.reload
        expect(epic1.payload["epicChildIds"]).to eq(%w[200])
        expect(epic2.payload["epicChildIds"]).to eq(%w[300 301])
      end
    end

    context "when the epic children endpoint is not available" do
      let!(:epic) { epic_issue(100, "DEMO-1") }

      it "logs a warning and continues" do
        allow(jira_client).to receive(:epic_issue_pages).with("DEMO-1")
          .and_raise(Import::JiraClient::UnsupportedEndpointError, "no endpoint (status 404)")
        allow(Rails.logger).to receive(:warn)

        expect { perform }.not_to raise_error

        expect(Rails.logger).to have_received(:warn).with(/Could not fetch children for epic DEMO-1/)
      end

      it "does not add epicChildIds to the payload" do
        allow(jira_client).to receive(:epic_issue_pages).with("DEMO-1")
          .and_raise(Import::JiraClient::UnsupportedEndpointError, "no endpoint (status 404)")

        perform

        epic.reload
        expect(epic.payload).not_to have_key("epicChildIds")
      end
    end

    context "without epics" do
      let!(:regular_issue) do
        create(:jira_issue,
               jira_import:,
               jira_project:,
               origin_id: "200",
               payload: {
                 "id" => "200",
                 "key" => "DEMO-2",
                 "fields" => {
                   "issuetype" => { "id" => "10001", "name" => "Story" },
                   "summary" => "Regular issue"
                 }
               })
      end

      it "does not make any API calls" do
        allow(jira_client).to receive(:epic_issue_pages)

        perform

        expect(jira_client).not_to have_received(:epic_issue_pages)
      end
    end

    context "when the import is aborting" do
      let!(:epic) { epic_issue(100, "DEMO-1") }

      before do
        allow(jira_client).to receive(:epic_issue_pages).with("DEMO-1")
          .and_return(epic_issues_pages([]))

        # rubocop:disable-next RSpec/AnyInstance
        allow_any_instance_of(Import::JiraImport)
          .to receive(:in_state?).with(:import_aborting).and_return(true)
      end

      it "stops iterating and reports the abortion" do
        expect { perform }.to raise_error(Import::ProgressableJob::AbortionError)
      end
    end
  end

  describe "#progress" do
    subject(:job) { described_class.new(jira_import.id) }

    context "when no cursor is set" do
      it "returns zeros" do
        expect(job.progress).to eq({ current: 0, total: 0, percentage: 0 })
      end
    end

    context "when there are epics" do
      let!(:epic1) { epic_issue(100, "DEMO-1") }
      let!(:epic2) { epic_issue(101, "DEMO-2") }

      it "calculates progress based on cursor position" do
        jira_import.set_job_cursor(job, epic1.id)

        progress = job.progress
        expect(progress[:total]).to eq(2)
        expect(progress[:current]).to eq(1)
        expect(progress[:percentage]).to eq(50.0)
      end

      it "returns 100% when all epics are processed" do
        jira_import.set_job_cursor(job, epic2.id)

        progress = job.progress
        expect(progress[:total]).to eq(2)
        expect(progress[:current]).to eq(2)
        expect(progress[:percentage]).to eq(100.0)
      end
    end
  end
end
