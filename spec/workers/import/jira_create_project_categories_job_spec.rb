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

RSpec.describe Import::JiraCreateProjectCategoriesJob,
               with_settings: { work_packages_identifier: Setting::WorkPackageIdentifier::SEMANTIC } do
  include_context "with jira project import data"

  let!(:jira_component) do
    create(:jira_component,
           jira_import:,
           jira_project:,
           origin_id: "10100",
           payload: { "id" => "10100", "name" => "Backend" })
  end

  before do
    create_project
  end

  def create_categories
    described_class.perform_now(jira_import.id, jira_project.id)
  end

  describe "#perform" do
    it "creates Category records for each JiraComponent" do
      expect { create_categories }.to change(Category, :count).by(1)
    end

    it "creates categories with correct attributes" do
      create_categories

      category = Category.find_by(name: "Backend")
      expect(category).to be_present
      expect(category.project.identifier).to eq(jira_project_key)
    end

    it "creates references for categories" do
      create_categories

      expect(jira_import.find_op_leg(jira_component)).to be_a(Category)
    end

    context "with multiple components" do
      let!(:jira_component2) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10101",
               payload: { "id" => "10101", "name" => "Frontend" })
      end

      it "creates all categories" do
        expect { create_categories }.to change(Category, :count).by(2)
      end
    end

    context "when category with same name already exists" do
      let(:project) { Project.find_by(identifier: jira_project_key) }

      before do
        Category.create!(project:, name: "Backend")
      end

      it "does not create duplicate category" do
        expect { create_categories }.not_to change(Category, :count)
      end

      it "links to existing category" do
        create_categories

        expect(jira_import.find_op_leg(jira_component)).to be_a(Category)
        expect(jira_import.find_op_leg(jira_component).name).to eq("Backend")
      end
    end

    context "when category with same name but different case exists" do
      let(:project) { Project.find_by(identifier: jira_project_key) }

      before do
        Category.create!(project:, name: "BACKEND")
      end

      it "does not create duplicate category (case insensitive)" do
        expect { create_categories }.not_to change(Category, :count)
      end

      it "links to existing category preserving its original name" do
        create_categories

        linked_category = jira_import.find_op_leg(jira_component)
        expect(linked_category.name).to eq("BACKEND")
      end
    end

    context "when the import is aborting" do
      before do
        # rubocop:disable-next RSpec/AnyInstance
        allow_any_instance_of(Import::JiraImport)
          .to receive(:in_state?).with(:import_aborting).and_return(true)
      end

      it "stops iterating and reports the abortion" do
        expect { create_categories }.to raise_error(Import::ProgressableJob::AbortionError)
      end
    end

    context "with assigneeType COMPONENT_LEAD" do
      let(:jira_user_payload) { JSON.parse(Rails.root.join("spec/fixtures/import/jira/user.json").read) }

      let!(:jira_user) do
        create(:jira_user,
               jira_import:,
               origin_id: "JIRAUSER10000",
               payload: jira_user_payload)
      end

      let!(:op_user) { create(:user, :locked, login: "component.lead", mail: "component.lead@example.com") }

      let!(:jira_user_reference) do
        create(:jira_open_project_reference,
               jira_import:,
               jira_entity_class: "Import::JiraUser",
               jira_entity_id: jira_user.id.to_s,
               op_entity_class: "User",
               op_entity_id: op_user.id.to_s)
      end

      let!(:jira_component) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10100",
               payload: {
                 "id" => "10100",
                 "name" => "Backend",
                 "assigneeType" => "COMPONENT_LEAD",
                 "lead" => { "key" => "JIRAUSER10000", "name" => "Component Lead" }
               })
      end

      before do
        create_project_role
      end

      it "sets the component lead as category default assignee" do
        create_categories

        category = Category.find_by(name: "Backend")
        expect(category.assigned_to).to eq(op_user)
      end

      it "makes the component lead a project member, but 'hidden'" do
        create_categories

        project = Project.find_by!(identifier: jira_project_key)
        expect(project.users).to eq([]) # returns not_locked by default
        expect(project.memberships.count).to eq(1)
        expect(project.memberships.first.user_id).to eq(op_user.id)
      end
    end

    context "with assigneeType PROJECT_LEAD" do
      let!(:jira_component) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10100",
               payload: {
                 "id" => "10100",
                 "name" => "Backend",
                 "assigneeType" => "PROJECT_LEAD",
                 "assignee" => { "key" => "JIRAUSER10000", "name" => "Project Lead" }
               })
      end

      it "creates category without default assignee (project lead is not migrated)" do
        create_categories

        category = Category.find_by(name: "Backend")
        expect(category.assigned_to).to be_nil
      end
    end

    context "with assigneeType PROJECT_DEFAULT and a lead" do
      let!(:jira_component) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10100",
               payload: {
                 "id" => "10100",
                 "name" => "Backend",
                 "assigneeType" => "PROJECT_DEFAULT",
                 "lead" => { "key" => "JIRAUSER10000", "name" => "Component Lead" },
                 "assignee" => { "key" => "JIRAUSER10000", "name" => "Project Default" }
               })
      end

      it "creates category without default assignee (lead is not used when assigneeType is PROJECT_DEFAULT)" do
        create_categories

        category = Category.find_by(name: "Backend")
        expect(category.assigned_to).to be_nil
      end
    end

    context "with assigneeType UNASSIGNED" do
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

      it "creates category without default assignee" do
        create_categories

        category = Category.find_by(name: "Backend")
        expect(category.assigned_to).to be_nil
      end
    end

    context "when component has no assigneeType (legacy data)" do
      let!(:jira_component) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10100",
               payload: { "id" => "10100", "name" => "Backend" })
      end

      it "creates category without default assignee" do
        create_categories

        category = Category.find_by(name: "Backend")
        expect(category.assigned_to).to be_nil
      end
    end

    context "when assigneeType is COMPONENT_LEAD but lead user is not found in import" do
      let!(:jira_component) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10100",
               payload: {
                 "id" => "10100",
                 "name" => "Backend",
                 "assigneeType" => "COMPONENT_LEAD",
                 "lead" => { "key" => "UNKNOWN_USER", "name" => "Unknown User" }
               })
      end

      it "creates category without default assignee and logs a warning" do
        allow(Rails.logger).to receive(:warn).and_call_original

        create_categories

        category = Category.find_by(name: "Backend")
        expect(category.assigned_to).to be_nil
        expect(Rails.logger).to have_received(:warn).with(/UNKNOWN_USER.*not found.*without default assignee/)
      end
    end

    context "when assigneeType is COMPONENT_LEAD but lead key is missing" do
      let!(:jira_component) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10100",
               payload: {
                 "id" => "10100",
                 "name" => "Backend",
                 "assigneeType" => "COMPONENT_LEAD"
               })
      end

      it "creates category without default assignee and logs a warning" do
        allow(Rails.logger).to receive(:warn).and_call_original

        create_categories

        category = Category.find_by(name: "Backend")
        expect(category.assigned_to).to be_nil
        expect(Rails.logger).to have_received(:warn).with(/COMPONENT_LEAD but no lead user key/)
      end
    end
  end

  describe "#progress" do
    subject(:job) { described_class.new(jira_import.id, jira_project.id) }

    context "when no cursor is set" do
      it "returns zeros" do
        expect(job.progress).to eq({ current: 0, total: 0, percentage: 0 })
      end
    end

    context "when cursor is set" do
      let!(:jira_component2) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10101",
               payload: { "id" => "10101", "name" => "Frontend" })
      end

      let!(:jira_component3) do
        create(:jira_component,
               jira_import:,
               jira_project:,
               origin_id: "10102",
               payload: { "id" => "10102", "name" => "API" })
      end

      it "calculates progress based on cursor position" do
        jira_import.set_job_cursor(job, jira_component2.id)

        progress = job.progress
        expect(progress[:total]).to eq(3)
        expect(progress[:current]).to eq(2)
        expect(progress[:percentage]).to eq(66.67)
      end

      it "returns 100% when all components are processed" do
        jira_import.set_job_cursor(job, jira_component3.id)

        progress = job.progress
        expect(progress[:total]).to eq(3)
        expect(progress[:current]).to eq(3)
        expect(progress[:percentage]).to eq(100.0)
      end
    end
  end

  describe "#text" do
    subject(:job) { described_class.new(jira_import.id, jira_project.id) }

    it "returns localized text with project name" do
      expect(job.text).to include(jira_project_name)
    end
  end
end
