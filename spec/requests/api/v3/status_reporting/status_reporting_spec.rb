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

RSpec.describe "API v3 Status Reporting" do
  let(:root_path) { "/api/v3/status_reporting" }
  let(:type) { create(:type, name: "Status Report") }
  let(:milestone_type) { create(:type, name: "Milestone", is_milestone: true) }
  let(:project) { create(:project, public: false, types: [type, milestone_type]) }
  let(:status) { create(:status, name: "Submitted") }
  let(:revision_field) { create(:work_package_custom_field, name: "Revision", field_format: "int", is_for_all: true) }
  let(:reporter_field) { create(:work_package_custom_field, name: "Reporter", field_format: "user", is_for_all: true) }
  let(:user) do
    create(:user, member_with_permissions: {
             project => %i[view_project view_work_packages add_work_packages edit_work_packages
                           edit_project manage_work_package_relations]
           })
  end
  let(:token) { create(:oauth_access_token, resource_owner: user) }
  let(:namespace) { "urn:uuid:db40575b-4728-4efb-950d-7c394796b821" }
  let(:payload) do
    {
      format: "openreport", formatVersion: "0.1",
      source: { system: "OpenProject", namespace: },
      project: {
        id: "11", identifier: project.identifier, name: project.name, description: "Assembly",
        status: "at_risk", progressPercent: 60, updatedAt: "2026-11-30T12:00:00Z"
      },
      report: {
        id: "22", type: { name: type.name }, title: "November", summary: "First version",
        workflowStatus: { name: status.name }, reporter: { id: "555", name: user.name },
        revision: 1, period: { start: "2026-11-02", end: "2026-11-30" },
        attributes: [{ id: "98765", name: revision_field.name, fieldType: "int", value: 1 }]
      },
      sections: [{
        name: "Milestones", items: [{
          id: "33", type: { name: milestone_type.name }, title: "Commissioning", workflowStatus: { name: status.name },
          startDate: "2026-12-14", dueDate: "2026-12-14", updatedAt: "2026-11-30T12:00:00Z"
        }]
      }]
    }
  end

  def send_report(body = payload, access_token: token)
    header "Content-Type", "application/json"
    header "Authorization", "Bearer #{access_token.plaintext_token}" if access_token
    post "#{root_path}/reports", body.to_json
  end

  def received_report
    WorkPackage.find(JSON.parse(last_response.body).fetch("workPackageId"))
  end

  it "advertises only the supported format before authentication" do
    get root_path

    expect(last_response).to have_http_status(:ok)
    expect(JSON.parse(last_response.body)).to eq("format" => "openreport", "formatVersion" => "0.1")
  end

  it "requires a user-bound OAuth token for report writes" do
    send_report(access_token: nil)

    expect(last_response).to have_http_status(:unauthorized)
    expect(StatusReporting::Source.count).to eq(0)
  end

  context "with the built-in report type" do
    let(:type) { create(:type, name: "Status Report", system_key: Type::STATUS_REPORT_KEY) }
    let(:status) { create(:status, name: "Milestone complete") }
    let(:role) { project.members.find_by!(principal: user).roles.sole }
    let(:delivery_id) { "a3e49c98-9c08-4aa3-8db6-b00dd7a8796c" }
    let!(:initial_status) { create(:default_status, name: "Draft", system_key: StatusReporting::Workflow::DRAFT) }

    before do
      create(:priority, is_default: true)
      variant = project.type_variant(type)
      variant.pdf_export_templates.toggle("status_report")
      variant.save!
      create(:status_transition, workflow: project.type_variant(milestone_type).workflow,
                                 role:, old_status: initial_status, new_status: status)
      payload[:deliveryId] = delivery_id
      payload[:report][:type] = { name: "Statusbericht", systemKey: Type::STATUS_REPORT_KEY }
      payload[:report][:workflowStatus] = { name: "Only in the source workflow" }
      payload[:report].delete(:attributes)
    end

    it "maps the report type, uses the target workflow and journals the delivery ID", :aggregate_failures do
      send_report

      expect(last_response).to have_http_status(:created), last_response.body
      report = received_report
      expect(report).to have_attributes(author: user, reporter: user, type:, status: initial_status)
      expect(WorkPackage.find_by!(subject: "Commissioning").status).to eq(status)
      expect(report.journals.last).to have_attributes(user:, notes: /#{delivery_id}/)
      expect(StatusReporting::Revision.sole.delivery_id).to eq(delivery_id)

      expect { send_report }.not_to change(Journal, :count)
      expect(last_response).to have_http_status(:ok)
      expect(JSON.parse(last_response.body)).to include("replayed" => true)

      payload[:report].merge!(revision: 2, summary: "Changed")
      send_report
      expect(last_response).to have_http_status(:conflict)
      expect(report.reload.description).to eq("First version")

      local_status = create(:status, name: "Under assessment")
      report.update!(status: local_status)

      payload[:deliveryId] = "8444ed4c-1376-4b89-a4e4-f3a0dac665b2"
      send_report
      expect(last_response).to have_http_status(:ok), last_response.body
      expect(received_report).to eq(report)
      expect(report.reload).to have_attributes(description: "Changed", status: local_status)
    end

    context "with configured target automations", with_ee: %i[custom_actions] do
      let(:review) { create(:status, name: "Under review") }
      let(:recheck) { create(:status, name: "Needs another review") }

      before do
        project.update!(enabled_module_names: project.enabled_module_names | %w[status_reporting])
        automate_status_transition(Automations::Triggers::StatusReportReceived.new, initial_status, review)
        automate_status_transition(Automations::Triggers::StatusReportUpdated.new, review, recheck)
      end

      def automate_status_transition(trigger, old_status, new_status)
        workflow = project.type_variant(type).workflow
        create(:status_transition, workflow:, role:, old_status:, new_status:)
        create(:automation,
               triggers: [trigger],
               actions: [Automations::Actions::Status.new(values: [new_status.id])])
      end

      it "runs each trigger only for an accepted creation or new revision", :aggregate_failures do
        send_report
        expect(last_response).to have_http_status(:created), last_response.body
        report = received_report
        expect(report.status).to eq(review)

        send_report
        expect(last_response).to have_http_status(:ok), last_response.body
        expect(report.reload.status).to eq(review)

        payload[:report].merge!(revision: 2, summary: "Changed")
        send_report
        expect(last_response).to have_http_status(:conflict)
        expect(report.reload.status).to eq(review)

        payload[:deliveryId] = SecureRandom.uuid
        send_report
        expect(last_response).to have_http_status(:ok), last_response.body
        expect(report.reload).to have_attributes(description: "Changed", status: recheck)
      end
    end

    it "requires permission to add the target report" do
      recipient = create(:user, member_with_permissions: { project => %i[view_project view_work_packages edit_project] })
      restricted_token = create(:oauth_access_token, resource_owner: recipient)

      send_report(access_token: restricted_token)

      expect(last_response).to have_http_status(:forbidden)
      expect(StatusReporting::Revision.count).to be_zero
    end

    it "updates the native reporter through the normal work package API" do
      report = create(:work_package, project:, type:, status:)
      header "Content-Type", "application/json"
      header "Authorization", "Bearer #{token.plaintext_token}"

      patch "/api/v3/work_packages/#{report.id}", {
        lockVersion: report.lock_version,
        _links: { reporter: { href: "/api/v3/users/#{user.id}" } }
      }.to_json

      expect(last_response).to have_http_status(:ok), last_response.body
      expect(report.reload.reporter).to eq(user)
    end
  end

  context "with a user-bound OAuth token" do
    before do
      create(:priority, is_default: true)
      variant = project.type_variant(type)
      field_names = [revision_field.attribute_name, reporter_field.attribute_name]
      variant.attribute_groups = variant.default_attribute_groups + [["Certification", field_names]]
      variant.pdf_export_templates.toggle("status_report")
      variant.pdf_export_templates.update_settings(
        "status_report",
        revision_custom_field_id: revision_field.id,
        reporter_custom_field_id: reporter_field.id
      )
      variant.save!
    end

    it "imports project metadata and work packages, relating them and journaling as the OAuth user", :aggregate_failures do
      send_report

      expect(last_response).to have_http_status(:created), last_response.body
      report = received_report
      milestone = WorkPackage.find_by!(subject: "Commissioning")
      expect(report).to have_attributes(subject: "November", description: "First version", author: user)
      expect(report.journals.last).to have_attributes(user:, notes: /revision 1/)
      expect(report.typed_custom_value_for(revision_field)).to eq(1)
      expect(report.typed_custom_value_for(reporter_field)).to eq(user)
      expect(Relation.of_work_package(report).sole.other_work_package(report)).to eq(milestone)
      expect(milestone).to have_attributes(author: user, due_date: Date.new(2026, 12, 14))
      expect(project.reload).to have_attributes(progress_percent: 60, status_code: "at_risk", description: "Assembly")
    end

    it "deduplicates replayed revisions and updates the same report and milestone", :aggregate_failures do
      first_payload = payload.deep_dup
      send_report(first_payload)
      expect(last_response).to have_http_status(:created), last_response.body
      report = received_report
      milestone = WorkPackage.find_by!(subject: "Commissioning")
      new_payload = payload.deep_dup
      new_payload[:report].merge!(revision: 2, summary: "Updated")
      new_payload[:report][:attributes].first[:value] = 2
      new_payload[:sections].first[:items].first.merge!(
        startDate: "2026-12-15", dueDate: "2026-12-15", updatedAt: "2026-12-01T10:00:00Z"
      )

      send_report(new_payload)
      expect(last_response).to have_http_status(:ok)
      expect(received_report).to eq(report)
      expect(report.reload.description).to eq("Updated")
      expect(milestone.reload.due_date).to eq(Date.new(2026, 12, 15))
      expect(report.journals.last).to have_attributes(user:, notes: /revision 2/)

      expect { send_report(first_payload) }.not_to change(Journal, :count)
      expect(last_response).to have_http_status(:ok)
      expect(JSON.parse(last_response.body).fetch("replayed")).to be(true)
      expect(report.reload.description).to eq("Updated")
    end

    it "links the same milestone across periods without overwriting it with an older source snapshot", :aggregate_failures do
      send_report
      expect(last_response).to have_http_status(:created), last_response.body
      milestone = WorkPackage.find_by!(subject: "Commissioning")
      earlier = payload.deep_dup
      earlier[:project].merge!(progressPercent: 10, updatedAt: "2026-10-30T12:00:00Z")
      earlier[:report].merge!(id: "24", period: { start: "2026-10-01", end: "2026-10-30" })
      earlier[:sections].first[:items].first.merge!(
        startDate: "2026-12-01", dueDate: "2026-12-01", updatedAt: "2026-10-30T12:00:00Z"
      )

      send_report(earlier)

      expect(last_response).to have_http_status(:created), last_response.body
      expect(Relation.of_work_package(received_report).sole.other_work_package(received_report)).to eq(milestone)
      expect(milestone.reload.due_date).to eq(Date.new(2026, 12, 14))
      expect(project.reload.progress_percent).to eq(60)
    end

    it "rejects a conflicting reuse of the source namespace by a different OAuth application" do
      send_report
      expect(last_response).to have_http_status(:created), last_response.body

      other_token = create(:oauth_access_token, resource_owner: user)
      send_report(access_token: other_token)

      expect(last_response).to have_http_status(:conflict)
    end

    it "rolls back project metadata and the report when a linked type cannot be mapped", :aggregate_failures do
      payload[:sections].first[:items].first[:type][:name] = "Unknown milestone"
      original_description = project.description

      expect { send_report }.not_to change(WorkPackage, :count)

      expect(last_response).to have_http_status(:unprocessable_content)
      expect(project.reload.description).to eq(original_description)
      expect(StatusReporting::Source.count).to eq(0)
    end
  end
end
