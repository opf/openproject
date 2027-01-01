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
  shared_let(:jira) { create(:jira) }
  shared_let(:author) { create(:user) }
  shared_let(:jira_import) { create(:jira_import, jira:, author:) }

  let(:fields) do
    [
      { "id" => "customfield_10105",
        "name" => "Epicish Name",
        "schema" => { "type" => "string", "custom" => "com.pyxis.greenhopper.jira:gh-epic-label" } }
    ]
  end
  let(:jira_client) { instance_double(Import::JiraClient, fields:, epic_issue_pages: epic_issues_pages([])) }
  let!(:jira_project) do
    create(:jira_project, jira_import:, origin_id: "10000", payload: { "id" => "10000", "key" => "DEMO", "name" => "Demo" })
  end

  def epic_issue(id, key, type: "Epic", epic_name: "Epic #{key}")
    create(:jira_issue,
           jira_import:,
           jira_project:,
           origin_id: id.to_s,
           payload: {
             "id" => id.to_s,
             "key" => key,
             "fields" => {
               "issuetype" => { "id" => "10000", "name" => type },
               "customfield_10105" => epic_name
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

  before { allow(Import::JiraClient).to receive(:new).and_return(jira_client) }

  describe "#perform" do
    subject(:perform) { described_class.perform_now(jira_import.id) }

    context "with epics having children" do
      let!(:epic) { epic_issue(100, "DEMO-1") }

      it "collects the children of all response pages" do
        allow(jira_client).to receive(:epic_issue_pages).with("DEMO-1")
          .and_return(epic_issues_pages(
                        [child_issue_response(200, "DEMO-2")],
                        [child_issue_response(201, "DEMO-3")]
                      ))

        perform

        expect(epic.reload.payload["epicChildIds"]).to eq(%w[200 201])
      end

      it "handles epic with no children" do
        perform
        expect(epic.reload.payload["epicChildIds"]).to eq([])
      end
    end

    context "with multiple epics" do
      let!(:epic1) { epic_issue(100, "DEMO-1") }
      let!(:epic2) { epic_issue(101, "DEMO-5") }
      let(:job) { described_class.new(jira_import.id) }

      it "fetches children for all epics" do
        allow(jira_client).to receive(:epic_issue_pages).with("DEMO-1")
          .and_return(epic_issues_pages([child_issue_response(200, "DEMO-2")]))
        allow(jira_client).to receive(:epic_issue_pages).with("DEMO-5")
          .and_return(epic_issues_pages([child_issue_response(300, "DEMO-6"), child_issue_response(301, "DEMO-7")]))

        perform

        expect(epic1.reload.payload["epicChildIds"]).to eq(%w[200])
        expect(epic2.reload.payload["epicChildIds"]).to eq(%w[300 301])
      end

      it "resumes after the stored position" do
        jira_import.set_job_cursor(job, "position" => epic1.id, "current" => 1, "total" => 2)

        perform

        expect(jira_client).not_to have_received(:epic_issue_pages).with("DEMO-1")
        expect(jira_client).to have_received(:epic_issue_pages).with("DEMO-5")
        expect(jira_import.get_job_cursor(job)).to eq(
          "position" => epic2.id, "current" => 2, "total" => 2
        )
      end
    end

    context "when the epic children endpoint is not available" do
      let!(:epic) { epic_issue(100, "DEMO-1") }

      it "logs a warning and continues without epic child IDs" do
        allow(jira_client).to receive(:epic_issue_pages).with("DEMO-1")
          .and_raise(Import::JiraClient::UnsupportedEndpointError, "no endpoint (status 404)")
        allow(Rails.logger).to receive(:warn)

        expect { perform }.not_to raise_error

        expect(Rails.logger).to have_received(:warn).with(/Could not fetch children for epic DEMO-1/)
        expect(epic.reload.payload).not_to have_key("epicChildIds")
      end
    end

    context "when the import is aborting" do
      let!(:epic) { epic_issue(100, "DEMO-1") }

      before do
        # rubocop:disable-next RSpec/AnyInstance
        allow_any_instance_of(Import::JiraImport)
          .to receive(:in_state?).with(:import_aborting).and_return(true)
      end

      it "stops iterating and reports the abortion" do
        expect { perform }.to raise_error(Import::ProgressableJob::AbortionError)
      end
    end

    context "when the epic type has another name" do
      let!(:epic) { epic_issue(100, "DEMO-1", type: "エピック") }

      it "fetches its children" do
        allow(jira_client).to receive(:epic_issue_pages).with("DEMO-1")
          .and_return(epic_issues_pages([child_issue_response(200, "DEMO-2")]))

        perform

        expect(epic.reload.payload["epicChildIds"]).to eq(%w[200])
      end
    end

    context "when the epic has no name set" do
      let!(:epic) { epic_issue(100, "DEMO-1", epic_name: nil) }

      it "does not fetch any children" do
        perform
        expect(jira_client).not_to have_received(:epic_issue_pages)
      end
    end

    context "when the instance does not return an epic name field" do
      let(:fields) { [] }
      let!(:epic1) { epic_issue(100, "DEMO-1") }

      it "does not fetch any children" do
        perform
        expect(jira_client).not_to have_received(:epic_issue_pages)
      end
    end
  end

  describe "#progress" do
    subject(:job) { described_class.new(jira_import.id) }

    it "returns all zeros when no cursor is set" do
      expect(job.progress).to eq({ current: 0, total: 0, percentage: 0 })
    end

    it "returns the progress stored by #perform" do
      epic_issue(100, "DEMO-1")
      epic_issue(101, "DEMO-5")
      described_class.perform_now(jira_import.id)

      expect(job.progress).to eq({ current: 2, total: 2, percentage: 100.0 })
    end
  end
end
