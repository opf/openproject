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

RSpec.describe Import::JiraFetchProjectComponentsJob do
  let(:jira) { create(:jira) }
  let(:author) { create(:user) }
  let(:jira_import) { create(:jira_import, jira:, author:) }
  let!(:jira_project) do
    create(:jira_project,
           jira_import:,
           origin_id: "10001",
           payload: { "id" => "10001", "key" => "TEST", "name" => "Test Project" })
  end

  let(:jira_client) { instance_double(Import::JiraClient) }

  before do
    allow(Import::JiraClient).to receive(:new).and_return(jira_client)
  end

  def fetch_components
    described_class.perform_now(jira_import.id, jira_project.id)
  end

  describe "#perform" do
    context "when API returns components" do
      let(:components_response) do
        [
          { "id" => "10100", "name" => "Backend", "description" => "Backend services" },
          { "id" => "10101", "name" => "Frontend", "description" => "UI components" }
        ]
      end

      before do
        allow(jira_client).to receive(:project_components)
          .with(project_id_or_key: "10001")
          .and_return(components_response)
      end

      it "creates JiraComponent records" do
        expect { fetch_components }.to change(Import::JiraComponent, :count).by(2)
      end

      it "stores component payloads correctly" do
        fetch_components

        backend = Import::JiraComponent.find_by(origin_id: "10100")
        expect(backend.payload["name"]).to eq("Backend")
        expect(backend.payload["description"]).to eq("Backend services")
        expect(backend.jira_project).to eq(jira_project)
        expect(backend.jira_import).to eq(jira_import)
      end

      it "upserts on duplicate origin_id" do
        fetch_components

        updated_response = [
          { "id" => "10100", "name" => "Backend Updated", "description" => "Updated description" }
        ]
        allow(jira_client).to receive(:project_components).and_return(updated_response)

        expect { fetch_components }.not_to change(Import::JiraComponent, :count)

        backend = Import::JiraComponent.find_by(origin_id: "10100")
        expect(backend.payload["name"]).to eq("Backend Updated")
      end
    end

    context "when API returns empty array" do
      before do
        allow(jira_client).to receive(:project_components)
          .with(project_id_or_key: "10001")
          .and_return([])
      end

      it "does not create any records" do
        expect { fetch_components }.not_to change(Import::JiraComponent, :count)
      end
    end
  end

  describe "#text" do
    subject(:job) { described_class.new(jira_import.id, jira_project.id) }

    it "returns localized text with project name" do
      expect(job.text).to include("Test Project")
    end
  end
end
