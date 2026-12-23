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

# Runs the import from the custom fields stage up to the work packages of two projects, because the values set by the job
# decide whether the work packages can be created.
#
# The import has to work the same on every plan, so the enterprise add-on is not enabled.
RSpec.describe Import::JiraSetProjectCustomFieldValuesJob do
  include_context "with a jira demo issue"

  let(:select_schema) { { "type" => "option", "custom" => "com.atlassian.jira.plugin.system.customfieldtypes:select" } }
  let(:checkbox_schema) do
    { "type" => "array", "items" => "option",
      "custom" => "com.atlassian.jira.plugin.system.customfieldtypes:multicheckboxes" }
  end
  let(:cascading_schema) do
    { "type" => "option-with-child", "custom" => "com.atlassian.jira.plugin.system.customfieldtypes:cascadingselect" }
  end

  let(:schema) { select_schema }
  let(:value) { { "value" => "High" } }
  let(:other_value) { { "value" => "Critical" } }
  let(:context_groups) do
    [context_group("ABC", %w[Low High]), context_group("XYZ", %w[Low Critical])]
  end

  let(:jira_issue_payload) { issue_payload("ABC", value) }
  let!(:other_jira_project) do
    create(:jira_project, jira_import:, origin_id: "10013",
                          payload: { "id" => "10013", "key" => "XYZ", "name" => "Other project",
                                     "description" => "", "projectKeys" => ["XYZ"] })
  end
  let!(:other_jira_issue) do
    create(:jira_issue, jira_import:, origin_id: "10406", jira_project: other_jira_project,
                        payload: issue_payload("XYZ", other_value))
  end
  let!(:jira_field) { create_jira_field(jira_import) }

  let(:project) { jira_import.find_op_leg!(jira_project) }
  let(:other_project) { jira_import.find_op_leg!(other_jira_project) }
  let(:custom_field) { WorkPackageCustomField.find_by!(name: "Severity") }

  def severity_fields
    WorkPackageCustomField.where("name LIKE 'Severity%'")
  end

  def context_group(project_key, options, issuetypes: ["10004"])
    allowed_values = options.map { it.is_a?(Hash) ? it : { "value" => it } }
    { "projects" => [project_key], "issuetypes" => issuetypes, "allowedValues" => allowed_values }
  end

  def create_jira_field(jira_import, id: "customfield_10900", groups: context_groups)
    create(:jira_field, jira_import:, origin_id: id,
                        payload: { "id" => id, "name" => "Severity", "schema" => schema,
                                   "contextGroups" => groups })
  end

  def issue_payload(project_key, value, issuetype: { "id" => "10004", "name" => "Bug" })
    payload = JSON.parse(Rails.root.join("spec/fixtures/import/jira/issue.json").read)
    payload["key"] = "#{project_key}-1"
    payload["fields"].merge!("project" => payload["fields"]["project"].merge("key" => project_key),
                             "issuetype" => issuetype,
                             "customfield_10900" => value)
    payload
  end

  def import_both_projects
    jira_import.update!(projects: [{ "id" => jira_project_id, "key" => jira_project_key, "name" => jira_project_name },
                                   { "id" => "10013", "key" => "XYZ", "name" => "Other project" }])
    Import::JiraCreateCustomFieldsJob.perform_now(jira_import.id)
    set_up_project_for_work_packages
    [Import::JiraCreateProjectJob,
     Import::JiraCreateProjectTypeVariantsJob,
     described_class,
     Import::JiraCreateProjectWorkPackagesJob].each { it.perform_now(jira_import.id, other_jira_project.id) }
    create_work_packages
  end

  def usable_values(project)
    custom_field.usable_values_in(project).map { it.is_a?(CustomOption) ? it.value : it.ancestry_path }
  end

  def imported_values(project)
    project.work_packages.sole.custom_values_for_custom_field(custom_field).map(&:formatted_value)
  end

  it "imports one custom field that offers each project its own options" do
    import_both_projects

    expect(severity_fields.pluck(:name, :project_specific_value_restriction)).to eq([["Severity", "allow"]])
    expect(custom_field.custom_options.pluck(:value)).to eq(%w[Low High Critical])
    expect(usable_values(project)).to contain_exactly("Low", "High")
    expect(usable_values(other_project)).to contain_exactly("Low", "Critical")
    expect(imported_values(project)).to eq(["High"])
    expect(imported_values(other_project)).to eq(["Critical"])
  end

  context "when the projects share their options" do
    let(:other_value) { { "value" => "Low" } }
    let(:context_groups) { [context_group("ABC", %w[Low High]).merge("projects" => %w[ABC XYZ])] }

    it "still activates the options per project, so that later imports can add projects with other options" do
      import_both_projects

      expect(custom_field.project_specific_value_restriction).to eq("allow")
      expect(usable_values(project)).to contain_exactly("Low", "High")
      expect(usable_values(other_project)).to contain_exactly("Low", "High")
    end
  end

  context "when an issue holds an option Jira no longer offers" do
    let(:value) { { "value" => "Retired" } }

    it "makes the option available in that project only" do
      import_both_projects

      expect(usable_values(project)).to contain_exactly("Low", "High", "Retired")
      expect(usable_values(other_project)).to contain_exactly("Low", "Critical")
      expect(imported_values(project)).to eq(["Retired"])
    end
  end

  context "when Jira reported no options for one of the projects" do
    let(:context_groups) { [context_group("ABC", %w[Low High]), context_group("DEF", %w[Low Medium])] }

    it "only offers the option its issue holds" do
      import_both_projects

      expect(usable_values(other_project)).to eq(["Critical"])
      expect(imported_values(other_project)).to eq(["Critical"])
    end
  end

  context "when the options differ by issue type within a project" do
    let(:story) { { "id" => "10005", "name" => "Story" } }
    let(:context_groups) do
      [context_group("ABC", %w[Low High]),
       context_group("ABC", %w[Minor Major], issuetypes: ["10005"]),
       context_group("XYZ", %w[Low Critical])]
    end

    before do
      create(:jira_issue_type, jira_import:, origin_id: "10005", payload: story)
      payload = issue_payload("ABC", { "value" => "Major" }, issuetype: story).merge("key" => "ABC-2")
      create(:jira_issue, jira_import:, origin_id: "10407", jira_project:, payload:)
    end

    it "imports a separate custom field for the issue type with other options" do
      import_both_projects

      default_field = severity_fields.find_by!(name: "Severity")
      story_field = severity_fields.find_by!(name: "Severity (Story)")
      expect(severity_fields.count).to eq(2)
      expect(default_field.usable_values_in(project).pluck(:value)).to contain_exactly("Low", "High")
      expect(default_field.usable_values_in(other_project).pluck(:value)).to contain_exactly("Low", "Critical")
      expect(story_field.custom_options.pluck(:value)).to contain_exactly("Minor", "Major")
    end

    it "gives each work package the custom field of its type only" do
      import_both_projects

      values = project.work_packages.to_h do |work_package|
        fields = work_package.available_custom_fields.select { it.name.start_with?("Severity") }
        [work_package.type.name, fields.to_h { [it.name, work_package.public_send(it.attribute_getter)] }]
      end
      expect(values).to eq("Bug" => { "Severity" => "High" }, "Story" => { "Severity (Story)" => "Major" })
    end
  end

  context "when the options differ in case only" do
    let(:other_value) { { "value" => "low" } }
    let(:context_groups) { [context_group("ABC", %w[Low High]), context_group("XYZ", %w[low Critical])] }

    it "treats them as the same option, spelled as first seen" do
      import_both_projects

      expect(custom_field.custom_options.pluck(:value)).to eq(%w[Low High Critical])
      expect(usable_values(other_project)).to contain_exactly("Low", "Critical")
      expect(imported_values(other_project)).to eq(["Low"])
    end
  end

  context "with a checkbox field that has a single option in one project" do
    let(:schema) { checkbox_schema }
    let(:value) { [{ "value" => "Low" }] }
    let(:other_value) { [{ "value" => "Low" }, { "value" => "Critical" }] }
    let(:context_groups) { [context_group("ABC", %w[Low]), context_group("XYZ", %w[Low Critical])] }

    it "imports one multi-value list" do
      import_both_projects

      expect(custom_field).to have_attributes(name: "Severity", field_format: "list", multi_value: true)
      expect(usable_values(project)).to contain_exactly("Low")
      expect(imported_values(project)).to eq(["Low"])
      expect(imported_values(other_project)).to contain_exactly("Low", "Critical")
    end
  end

  context "with a cascading select field" do
    let(:schema) { cascading_schema }
    let(:value) { { "value" => "Animals", "child" => { "value" => "Cat" } } }
    let(:other_value) { { "value" => "Animals", "child" => { "value" => "Dog" } } }
    let(:context_groups) do
      [context_group("ABC", [{ "value" => "Animals", "children" => [{ "value" => "Cat" }] }]),
       context_group("XYZ", [{ "value" => "Animals", "children" => [{ "value" => "Dog" }] }])]
    end

    it "restricts the flattened options" do
      import_both_projects

      expect(custom_field.field_format).to eq("list")
      expect(usable_values(project)).to contain_exactly("Animals", "Animals / Cat")
      expect(imported_values(other_project)).to contain_exactly("Animals", "Animals / Dog")
    end

    context "with hierarchies", with_ee: %i[custom_field_hierarchies] do
      it "restricts the hierarchy items" do
        import_both_projects

        expect(custom_field.field_format).to eq("hierarchy")
        expect(usable_values(project)).to contain_exactly("Animals", "Animals / Cat")
        expect(usable_values(other_project)).to contain_exactly("Animals", "Animals / Dog")
        expect(project.work_packages.sole.typed_custom_value_for(custom_field).label).to eq("Cat")
      end
    end
  end

  context "when a second Jira field shares the custom field" do
    before do
      create_jira_field(jira_import, id: "customfield_10901",
                                     groups: [context_group("ABC", %w[Low Critical]), context_group("XYZ", %w[High])])
      jira_issue.payload["fields"]["customfield_10901"] = { "value" => "Critical" }
      jira_issue.save!
      other_jira_issue.payload["fields"]["customfield_10901"] = { "value" => "High" }
      other_jira_issue.save!
    end

    it "keeps the options of both available" do
      import_both_projects

      expect(usable_values(project)).to contain_exactly("Low", "High", "Critical")
    end
  end

  context "when an earlier import created the custom field" do
    let!(:existing) do
      create(:list_wp_custom_field, :project_specific_allowlist,
             name: "Severity", multi_value: false, possible_values: %w[Low High Critical Blocker])
    end

    it "reuses it and activates the options of the imported projects" do
      import_both_projects

      expect(custom_field).to eq(existing)
      expect(usable_values(project)).to contain_exactly("Low", "High")
      expect(usable_values(other_project)).to contain_exactly("Low", "Critical")
    end
  end

  context "when a custom field without restrictions is reused" do
    let(:unrelated_project) { create(:project) }
    let!(:existing) do
      create(:list_wp_custom_field, name: "Severity", multi_value: false, possible_values: %w[Low High Critical Blocker])
    end

    it "blocks the options the imported projects do not have in Jira, leaving other projects alone" do
      import_both_projects

      expect(custom_field).to eq(existing)
      expect(custom_field.project_specific_value_restriction).to eq("block")
      expect(usable_values(project)).to contain_exactly("Low", "High")
      expect(usable_values(other_project)).to contain_exactly("Low", "Critical")
      expect(usable_values(unrelated_project)).to contain_exactly("Low", "High", "Critical", "Blocker")
    end
  end
end
