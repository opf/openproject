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

RSpec.describe Import::JiraCreateProjectWorkPackagesJob, :webmock do
  include_context "with a jira demo issue"

  # Issue with values for all custom field types
  # (spec/fixtures/import/jira/issue_with_custom_fields.json)

  describe "story points" do
    let(:story_points_value) { 5.0 }
    let(:jira_issue_payload) { super().deep_merge("fields" => { "customfield_10500" => story_points_value }) }
    let(:work_package) { WorkPackage.find("DPPP-6") }

    before do
      set_up_project_for_work_packages
      create(:jira_field, jira_import:,
                          origin_id: "customfield_10500",
                          payload: {
                            "id" => "customfield_10500",
                            "name" => "Story Points",
                            "schema" => {
                              "type" => "number",
                              "custom" => "com.atlassian.jira.plugin.system.customfieldtypes:float",
                              "customId" => 10500
                            }
                          })
    end

    it "sets the story points on the work package and does not create a custom field" do
      expect { create_work_packages }.not_to change(WorkPackageCustomField, :count)
      expect(work_package.story_points).to eq(5)
    end

    context "without a value" do
      let(:story_points_value) { nil }

      it "imports the work package without story points" do
        create_work_packages

        expect(work_package.story_points).to be_nil
      end
    end

    context "with another number field" do
      let(:jira_issue_payload) { super().deep_merge("fields" => { "customfield_10501" => 8.0 }) }

      before do
        create(:jira_field,
               jira_import:,
               origin_id: "customfield_10501",
               payload: { "id" => "customfield_10501",
                          "name" => "Original story points",
                          "schema" => { "type" => "number",
                                        "custom" => "com.atlassian.jira.plugin.system.customfieldtypes:float",
                                        "customId" => 10501 } })
      end

      it "still imports it as a custom field" do
        create_work_packages

        custom_field = WorkPackageCustomField.find_by!(name: "Original story points")
        expect(work_package.send(custom_field.attribute_getter).to_f).to eq(8.0)
        expect(work_package.story_points).to eq(5)
      end
    end

    context "with another non-numeric story points field" do
      let(:jira_issue_payload) { super().deep_merge("fields" => { "customfield_10501" => "8" }) }

      before do
        create(:jira_field,
               jira_import:,
               origin_id: "customfield_10501",
               payload: { "id" => "customfield_10501",
                          "name" => "Story Points",
                          "schema" => { "type" => "string",
                                        "custom" => "com.atlassian.jira.plugin.system.customfieldtypes:textfield",
                                        "customId" => 10501 } })
      end

      it "still imports it as a custom field" do
        create_work_packages

        custom_field = WorkPackageCustomField.find_by!(name: "Story Points")
        expect(work_package.send(custom_field.attribute_getter)).to eq("8")
        expect(work_package.story_points).to eq(5)
      end
    end

    context "when backlogs aren't enabled by default", with_settings: { default_projects_modules: %w[work_package_tracking] } do
      let(:op_project) { Project.find_by!(identifier: jira_project_key) }

      it "enables backlogs for the project" do
        expect { create_work_packages }.to change { op_project.reload.module_enabled?(:backlogs) }.to(true)
      end

      context "without story points" do
        let(:story_points_value) { nil }

        it "does not enable for the project" do
          expect { create_work_packages }.not_to change { op_project.reload.module_enabled?(:backlogs) }.from(false)
        end
      end
    end
  end
end
