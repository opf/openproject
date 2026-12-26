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

RSpec.describe McpTools::SearchWorkPackages do
  subject(:mcp_request) do
    header "Authorization", "Bearer #{access_token.plaintext_token}"
    header "Content-Type", "application/json"
    post "/mcp", request_body.to_json
  end

  let(:access_token) { create(:oauth_access_token, scopes: "mcp", resource_owner: user) }
  let(:user) { create(:admin) }
  let(:request_body) do
    {
      jsonrpc: "2.0",
      id: "Test-Request",
      method: "tools/call",
      params: {
        name: "search_work_packages",
        arguments: call_args
      }
    }
  end
  let(:call_args) { { level_of_detail: "full" } }
  let(:parsed_results) { JSON.parse(last_response.body).fetch("result") }
  let(:result_items) { parsed_results.dig("structuredContent", "items") }

  let(:project) { create(:project) }
  let(:type) { create(:type) }
  let(:status) { create(:status) }
  let(:version) { create(:version, project:) }
  let(:assignee) { create(:user) }
  let(:author) { create(:user) }

  let!(:work_package_a) do
    create(:work_package,
           identifier: "PROJ-42",
           project:,
           type:,
           status:,
           version:,
           assigned_to: assignee,
           author:,
           subject: "First Work Package")
  end

  let!(:work_package_b) do
    create(:work_package,
           identifier: "PROJ-64",
           project:,
           type:,
           status:,
           subject: "Second Work Package")
  end

  let(:server_config) { create(:mcp_configuration, identifier: "mcp_server") }
  let(:tool_config) { create(:mcp_configuration, identifier: described_class.qualified_name) }

  before do
    server_config.save!
    tool_config.save!
  end

  it_behaves_like "MCP text tool"

  it "finds all work packages without filters" do
    mcp_request
    expect(result_items.size).to eq(2)
  end

  it "responds with properly formatted work packages" do
    mcp_request
    result_items.each do |work_package|
      expect(work_package.to_json).to match_json_schema.from_docs("work_package_model")
    end
  end

  it "removes html from the description" do
    subject
    result_items.each do |work_package|
      expect(work_package.fetch("description")).not_to have_key("html")
    end
  end

  it "removes unnecessary links from work packages, such as purely action-based links" do
    subject
    result_items.each do |work_package|
      # Spec is based on the assumption that we might have to increase this number over time, but rather not reduce it.
      # When you are here to increase it, maybe reflect on whether we should've filtered more links by now.
      expect(work_package.fetch("_links").size).to be < 40

      # it keeps non-action links, because they are still useful (non-exhaustive examples) ...
      expect(work_package.fetch("_links").keys).to include("status", "type", "assignee")

      # ... but rejects links that merely tell the client "what's possible to do" (non-exhaustive examples)
      expect(work_package.fetch("_links").keys).not_to include("logTime", "generate_pdf", "copy")
    end
  end

  context "when not requesting a full representation" do
    let(:call_args) { {} }

    it "finds all work packages" do
      mcp_request
      expect(result_items.size).to eq(2)
    end

    it "removes lots of attributes" do
      subject
      result_items.each do |work_package|
        expect(work_package.keys.size).to be < 15

        links = work_package.fetch("_links")
        expect(links.keys.size).to be < 10
      end
    end
  end

  describe "filtering by id" do
    context "when searching by a classic identifier" do
      let(:call_args) { { id: work_package_a.id } }

      it "finds the work package" do
        mcp_request
        expect(result_items.size).to eq(1)
        expect(result_items.first["id"]).to eq(work_package_a.id)
      end
    end

    context "when searching by a semantic identifier" do
      let(:call_args) { { id: work_package_a.identifier } }

      it "finds the work package" do
        mcp_request
        expect(result_items.size).to eq(1)
        expect(result_items.first["id"]).to eq(work_package_a.id)
      end
    end
  end

  describe "filtering by project_id" do
    let!(:other_work_package) { create(:work_package, subject: "Other Project WP") }

    let(:call_args) { { project_id: project.id } }

    it "finds only work packages in the specified project" do
      mcp_request
      expect(result_items.size).to eq(2)
      expect(result_items.pluck("id")).to contain_exactly(work_package_a.id, work_package_b.id)
    end
  end

  describe "filtering by status_id" do
    let!(:other_status_wp) { create(:work_package, project:, subject: "Different Status WP") }

    let(:call_args) { { status_id: status.id } }

    it "finds only work packages with the specified status" do
      mcp_request
      expect(result_items.size).to eq(2)
      expect(result_items.pluck("id")).to contain_exactly(work_package_a.id, work_package_b.id)
    end
  end

  describe "filtering by type_id" do
    let!(:other_type_wp) { create(:work_package, project:, subject: "Different Type WP") }

    let(:call_args) { { type_id: type.id } }

    it "finds only work packages with the specified type" do
      mcp_request
      expect(result_items.size).to eq(2)
      expect(result_items.pluck("id")).to contain_exactly(work_package_a.id, work_package_b.id)
    end
  end

  describe "filtering by assigned_to_id" do
    context "when searching for assigned work packages" do
      let(:call_args) { { assigned_to_id: assignee.id } }

      it "finds only work packages assigned to the specified user" do
        mcp_request
        expect(result_items.size).to eq(1)
        expect(result_items.first["id"]).to eq(work_package_a.id)
      end
    end

    context "when searching for unassigned work packages" do
      let(:call_args) { { assigned_to_id: nil } }

      it "finds only unassigned work packages" do
        mcp_request
        expect(result_items.size).to eq(1)
        expect(result_items.first["id"]).to eq(work_package_b.id)
      end
    end
  end

  describe "filtering by author_id" do
    let(:call_args) { { author_id: author.id } }

    it "finds only work packages created by the specified user" do
      mcp_request
      expect(result_items.size).to eq(1)
      expect(result_items.first["id"]).to eq(work_package_a.id)
    end
  end

  # Both params dispatch to the `with_target_version` / `without_target_version`
  # scopes; the query semantics (incl. observed_in divergence) are covered in
  # spec/models/work_package_spec.rb. Here we only assert the wiring: each param
  # reaches the right scope. `version_id` is the deprecated alias for the new
  # `target_version_id`, so both behave identically.
  %i[version_id target_version_id].each do |filter_name|
    describe "filtering by #{filter_name}" do
      context "with a version id" do
        let(:call_args) { { filter_name => version.id } }

        it "returns work packages targeting that version" do
          mcp_request
          expect(result_items.pluck("id")).to contain_exactly(work_package_a.id)
        end
      end

      context "with null" do
        let(:call_args) { { filter_name => nil } }

        it "returns work packages without a target version" do
          mcp_request
          expect(result_items.pluck("id")).to contain_exactly(work_package_b.id)
        end
      end
    end
  end

  describe "filtering by label_id" do
    let(:label) { create(:label) }

    before { work_package_a.labels << label }

    context "with a label id" do
      let(:call_args) { { label_id: label.id } }

      it "returns work packages carrying that label" do
        mcp_request
        expect(result_items.pluck("id")).to contain_exactly(work_package_a.id)
      end
    end

    context "with null" do
      let(:call_args) { { label_id: nil } }

      it "returns work packages without any label" do
        mcp_request
        expect(result_items.pluck("id")).to contain_exactly(work_package_b.id)
      end
    end
  end

  describe "filtering by subject" do
    context "with exact subject" do
      let(:call_args) { { subject: "First Work Package" } }

      it "finds the work package" do
        mcp_request
        expect(result_items.size).to eq(1)
        expect(result_items.first["id"]).to eq(work_package_a.id)
      end
    end

    context "with partial subject" do
      let(:call_args) { { subject: "First" } }

      it "finds the work package" do
        mcp_request
        expect(result_items.size).to eq(1)
        expect(result_items.first["id"]).to eq(work_package_a.id)
      end
    end

    context "with case-insensitive search" do
      let(:call_args) { { subject: "first work" } }

      it "finds the work package" do
        mcp_request
        expect(result_items.size).to eq(1)
        expect(result_items.first["id"]).to eq(work_package_a.id)
      end
    end

    context "with common term" do
      let(:call_args) { { subject: "Work Package" } }

      it "finds all matching work packages" do
        mcp_request
        expect(result_items.size).to eq(2)
      end
    end
  end

  describe "filtering by created_since and created_until" do
    let(:user) { create(:admin, preferences: { time_zone: "Etc/UTC" }) }
    let(:result_ids) { result_items.pluck("id") }

    before do
      work_package_a.update_columns(created_at: Time.utc(2026, 11, 10, 12))
      work_package_b.update_columns(created_at: Time.utc(2026, 11, 20, 23, 59))
    end

    context "with created_since" do
      let(:call_args) { { created_since: "2026-11-15" } }

      it "finds only work packages created on or after that day" do
        mcp_request
        expect(result_ids).to contain_exactly(work_package_b.id)
      end
    end

    context "with created_until" do
      let(:call_args) { { created_until: "2026-11-15" } }

      it "finds only work packages created on or before that day" do
        mcp_request
        expect(result_ids).to contain_exactly(work_package_a.id)
      end
    end

    context "with the same day for both bounds" do
      let(:call_args) { { created_since: "2026-11-20", created_until: "2026-11-20" } }

      it "finds work packages created at any time of that day" do
        mcp_request
        expect(result_ids).to contain_exactly(work_package_b.id)
      end
    end

    context "when the user's time zone is ahead of UTC" do
      let(:user) { create(:admin, preferences: { time_zone: "Europe/Berlin" }) }

      before do
        work_package_a.update_columns(created_at: Time.utc(2026, 11, 29, 23, 30))
      end

      context "with created_since" do
        let(:call_args) { { created_since: "2026-11-30" } }

        it "applies the day boundaries of the user's time zone" do
          mcp_request
          expect(result_ids).to contain_exactly(work_package_a.id)
        end
      end

      context "with created_until" do
        let(:call_args) { { created_until: "2026-11-29" } }

        it "applies the day boundaries of the user's time zone" do
          mcp_request
          expect(result_ids).to contain_exactly(work_package_b.id)
        end
      end

      context "with a date-time containing an offset" do
        let(:call_args) { { created_since: "2026-11-30T00:15:00+01:00" } }

        it "applies the given offset" do
          mcp_request
          expect(result_ids).to contain_exactly(work_package_a.id)
        end
      end

      context "with a date-time without an offset" do
        let(:call_args) { { created_until: "2026-11-29T23:45:00" } }

        it "reads it as UTC instead of the user's time zone" do
          mcp_request
          expect(result_ids).to contain_exactly(work_package_a.id, work_package_b.id)
        end
      end
    end
  end

  describe "filtering by updated_since and updated_until" do
    let(:user) { create(:admin, preferences: { time_zone: "Etc/UTC" }) }
    let(:result_ids) { result_items.pluck("id") }

    before do
      work_package_a.update_columns(updated_at: Time.utc(2026, 11, 10, 12))
      work_package_b.update_columns(updated_at: Time.utc(2026, 11, 20, 12))
    end

    context "with updated_since" do
      let(:call_args) { { updated_since: "2026-11-15" } }

      it "finds only work packages last updated on or after that day" do
        mcp_request
        expect(result_ids).to contain_exactly(work_package_b.id)
      end
    end

    context "with updated_until" do
      let(:call_args) { { updated_until: "2026-11-15" } }

      it "finds only work packages last updated on or before that day" do
        mcp_request
        expect(result_ids).to contain_exactly(work_package_a.id)
      end
    end

    context "with the updatedAt of a work package from a previous response" do
      let(:updated_at) { Time.utc(2026, 11, 20, 12, 0, 0, 123_456) }
      let(:rendered_updated_at) { API::V3::Utilities::DateTimeFormatter.format_datetime(updated_at) }

      before do
        work_package_b.update_columns(updated_at:)
      end

      context "as both bounds" do
        let(:call_args) { { updated_since: rendered_updated_at, updated_until: rendered_updated_at } }

        it "includes the work package, despite the truncated precision" do
          mcp_request
          expect(result_ids).to contain_exactly(work_package_b.id)
        end
      end

      context "when searching from the next millisecond on" do
        let(:call_args) { { updated_since: "2026-11-20T12:00:00.124Z" } }

        it "excludes the work package" do
          mcp_request
          expect(result_ids).to be_empty
        end
      end
    end
  end

  describe "filtering by start and finish date" do
    let(:result_ids) { result_items.pluck("id") }
    let!(:work_package_without_dates) { create(:work_package, project:, subject: "Unscheduled") }

    before do
      work_package_a.update_columns(start_date: Date.new(2026, 11, 2), due_date: Date.new(2026, 11, 6))
      work_package_b.update_columns(start_date: Date.new(2026, 11, 25), due_date: Date.new(2026, 12, 10))
    end

    context "with start_date_since" do
      let(:call_args) { { start_date_since: "2026-11-25" } }

      it "finds only work packages starting on or after that day" do
        mcp_request
        expect(result_ids).to contain_exactly(work_package_b.id)
      end
    end

    context "with start_date_until" do
      let(:call_args) { { start_date_until: "2026-11-24" } }

      it "finds only work packages starting on or before that day" do
        mcp_request
        expect(result_ids).to contain_exactly(work_package_a.id)
      end
    end

    context "with due_date_since" do
      let(:call_args) { { due_date_since: "2026-11-06" } }

      it "finds only work packages finishing on or after that day" do
        mcp_request
        expect(result_ids).to contain_exactly(work_package_a.id, work_package_b.id)
      end
    end

    context "with due_date_until" do
      let(:call_args) { { due_date_until: "2026-11-30" } }

      it "finds only work packages finishing on or before that day" do
        mcp_request
        expect(result_ids).to contain_exactly(work_package_a.id)
      end
    end

    context "when searching for work packages scheduled within a period" do
      let(:call_args) { { start_date_until: "2026-12-31", due_date_since: "2026-12-01" } }

      it "finds work packages overlapping the period" do
        mcp_request
        expect(result_ids).to contain_exactly(work_package_b.id)
      end
    end
  end

  describe "invalid date filters" do
    let(:error) { parsed_results.dig("structuredContent", "error") }

    %w[yesterday 2026-13-45].each do |value|
      context "with #{value}" do
        let(:call_args) { { created_since: value } }

        it "returns an error naming the parameter" do
          mcp_request
          expect(error).to eq("Invalid format for property 'created_since': Expected format like " \
                              "'YYYY-MM-DD (ISO 8601 date only)', but got '#{value}'.")
        end
      end
    end

    context "with an invalid date-time" do
      let(:call_args) { { updated_since: "2026-11-30T25:00:00Z" } }

      it "returns an error naming the parameter" do
        mcp_request
        expect(error).to eq("Invalid format for property 'updated_since': Expected format like " \
                            "'YYYY-MM-DDThh:mm:ss[.lll][+hh:mm] (any compatible ISO 8601 datetime)', " \
                            "but got '2026-11-30T25:00:00Z'.")
      end
    end

    context "with a date-time for the start date" do
      let(:call_args) { { start_date_since: "2026-11-30T10:00:00Z" } }

      it "returns an error, as start and finish dates take dates only" do
        mcp_request
        expect(error).to eq("Invalid format for property 'start_date_since': Expected format like " \
                            "'YYYY-MM-DD (ISO 8601 date only)', but got '2026-11-30T10:00:00Z'.")
      end
    end

    context "with a lower date-time bound after the upper bound" do
      let(:call_args) { { updated_since: "2026-11-20T12:00:00Z", updated_until: "2026-11-20T11:00:00Z" } }

      it "returns an error" do
        mcp_request
        expect(error).to eq("updated_since must not be after updated_until.")
      end
    end

    context "with a lower bound after the upper bound" do
      let(:call_args) { { due_date_since: "2026-12-01", due_date_until: "2026-11-30" } }

      it "returns an error" do
        mcp_request
        expect(error).to eq("due_date_since must not be after due_date_until.")
      end
    end
  end

  describe "combining multiple filters" do
    let(:call_args) { { project_id: project.id, assigned_to_id: assignee.id } }

    it "applies all filters" do
      mcp_request
      expect(result_items.size).to eq(1)
      expect(result_items.first["id"]).to eq(work_package_a.id)
    end

    context "with a date filter" do
      let!(:other_work_package) { create(:work_package, subject: "Other Project WP") }
      let(:call_args) { { project_id: project.id, created_since: "2026-11-15" } }

      before do
        work_package_a.update_columns(created_at: Time.utc(2026, 11, 10, 12))
        work_package_b.update_columns(created_at: Time.utc(2026, 11, 20, 12))
        other_work_package.update_columns(created_at: Time.utc(2026, 11, 20, 12))
      end

      it "applies the date filter together with the other filters" do
        mcp_request
        expect(result_items.pluck("id")).to contain_exactly(work_package_b.id)
      end
    end
  end

  context "when user cannot see work packages" do
    let(:user) { create(:user) }

    it "does not find any work packages" do
      mcp_request
      expect(result_items).to be_empty
    end
  end

  describe "pagination" do
    let(:page_size) { 10 }
    let(:overspilling_work_packages) { 5 }
    let(:work_packages_count) { page_size + overspilling_work_packages }
    let(:call_args) { { subject: "Stormtrooper" } }

    before do
      allow(described_class).to receive(:page_size).and_return(page_size)

      work_packages_count.times do |idx|
        create(:work_package,
               project:,
               type:,
               status:,
               subject: "Send Stormtrooper squad No. #{idx} to Jedi temple on Coruscant")
      end
    end

    it "returns only results up to the page size" do
      mcp_request
      expect(parsed_results.dig("structuredContent", "items").count).to eq(page_size)
    end

    it "indicates the total number of results" do
      mcp_request
      expect(parsed_results.dig("structuredContent", "total")).to eq(work_packages_count)
    end

    context "if another page is requested" do
      let(:call_args) { { subject: "Stormtrooper", page: 2 } }

      it "returns the requested page" do
        mcp_request
        expect(parsed_results.dig("structuredContent", "items").count).to eq(overspilling_work_packages)
      end
    end

    context "if the page is smaller than 1" do
      let(:call_args) { { subject: "Stormtrooper", page: 0 } }

      it_behaves_like "MCP tool execution error response"
    end

    context "if the page is not an integer" do
      let(:call_args) { { subject: "Stormtrooper", page: 1.5 } }

      it_behaves_like "MCP tool execution error response"
    end
  end
end
