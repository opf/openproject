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

RSpec.describe Import::JiraAgileFields::Epic do
  shared_let(:jira) { create(:jira) }

  describe ".from_client" do
    let(:jira_client) { instance_double(Import::JiraClient, fields:) }
    let(:fields) do
      [
        { "id" => "summary", "name" => "Summary",
          "schema" => { "type" => "string", "system" => "summary" } },
        { "id" => "cf1", "name" => "Epic Name",
          "schema" => { "type" => "string", "custom" => "com.pyxis.greenhopper.jira:gh-epic-label" } },
        { "id" => "cf2", "name" => "エピック名",
          "schema" => { "type" => "string", "custom" => "com.pyxis.greenhopper.jira:gh-epic-label" } },
        { "id" => "cf3", "name" => "Epic Name",
          "schema" => { "type" => "string", "custom" => "com.atlassian.jira.plugin.system.customfieldtypes:textfield" } },
        { "id" => "cf4", "name" => "Epic Link",
          "schema" => { "type" => "any", "custom" => "com.pyxis.greenhopper.jira:gh-epic-link" } },
        { "id" => "issuekey", "name" => "Key" }
      ]
    end

    subject(:service) { described_class.from_client(jira_client) }

    it "returns a service instance holding the keys of the epic name fields" do
      expect(service).to be_a(described_class)
      expect(service.instance_variable_get(:@keys)).to contain_exactly("cf1", "cf2")
    end
  end

  describe ".from_staged_fields" do
    shared_let(:author) { create(:user) }
    let(:jira_import) { create(:jira_import, jira:, author:) }
    let(:other_jira_import) { create(:jira_import, jira:, author:) }
    let(:service) { described_class.from_staged_fields(jira_import) }

    subject(:keys) { service.instance_variable_get(:@keys) }

    it "returns a service instance with the keys of the staged import's epic name fields" do
      create(:jira_field, jira_import:, origin_id: "cf1", payload: {
               "id" => "cf1", "name" => "Epic Name",
               "schema" => { "type" => "string", "custom" => "com.pyxis.greenhopper.jira:gh-epic-label" }
             })
      create(:jira_field, jira_import:, origin_id: "cf2", payload: {
               "id" => "cf2", "name" => "エピック名",
               "schema" => { "type" => "string", "custom" => "com.pyxis.greenhopper.jira:gh-epic-label" }
             })
      create(:jira_field, jira_import:, origin_id: "cf3", payload: {
               "id" => "cf3", "name" => "Epic Name",
               "schema" => { "type" => "string" }
             })
      create(:jira_field, jira_import: other_jira_import, origin_id: "cf4", payload: {
               "id" => "cf4", "name" => "Epic Name",
               "schema" => { "type" => "string", "custom" => "com.pyxis.greenhopper.jira:gh-epic-label" }
             })
      create(:jira_field, jira_import:, origin_id: "cf5", payload: {
               "id" => "cf5", "name" => "Epic Name",
               "schema" => { "type" => "string", "custom" => "gh-epic-label" }
             })
      expect(service).to be_a(described_class)
      expect(keys).to contain_exactly("cf1", "cf2")
    end
  end

  describe "#epic_issues" do
    shared_let(:jira_import) { create(:jira_import, jira:, author: create(:user)) }
    shared_let(:jira_project) { create(:jira_project, jira_import:) }

    let(:keys) { %w[cf1] }
    let(:scope) { Import::JiraIssue.where(jira_import:) }

    subject(:epic_issues) { described_class.new(keys).epic_issues(scope) }

    def stage_issue(fields, type: "Epic", **attrs)
      create(:jira_issue, jira_import:, jira_project:,
                          payload: { "fields" => { "issuetype" => { "name" => type }, **fields } },
                          **attrs)
    end

    it "returns issues with an epic name field" do
      epic = stage_issue({ "cf1" => "Checkout" })
      japanese_epic = stage_issue({ "cf1" => "Payment" }, type: "エピック")
      stage_issue({ "cf1" => nil }, type: "Story")
      stage_issue({ "summary" => "Has no epic name" })

      expect(epic_issues).to contain_exactly(epic, japanese_epic)
    end

    context "when the given scope excludes an epic" do
      let(:scope) { super().where.not(origin_id: "200") }

      it "only returns issues of the scope" do
        epic = stage_issue({ "cf1" => "Workspace Epic" })
        stage_issue({ "cf1" => "Other Epic" }, origin_id: "200")

        expect(epic_issues).to contain_exactly(epic)
      end
    end

    context "with multiple keys" do
      let(:keys) { %w[cf1 cf2] }

      it "returns issues with at least one field set" do
        epic = stage_issue({ "cf1" => "Some Epic" })
        other_epic = stage_issue({ "cf2" => "Other Epic" })
        epic_with_both = stage_issue({ "cf1" => "Big Epic", "cf2" => "Big Epic" })

        expect(epic_issues).to contain_exactly(epic, other_epic, epic_with_both)
      end
    end

    context "without keys" do
      let(:keys) { [] }

      it "returns nothing" do
        stage_issue({ "cf1" => "Epic Name" })
        expect(epic_issues).to be_empty
      end
    end
  end
end
