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

RSpec.describe StatusReporting::DeliverReportService do
  let(:type) { create(:type, name: Type::STATUS_REPORT_NAME, system_key: Type::STATUS_REPORT_KEY) }
  let(:role) do
    create(:project_role, permissions: %i[view_work_packages edit_work_packages export_work_packages])
  end
  let(:user) { create(:user) }
  let(:project) do
    create(:project,
           types: [type],
           member_with_roles: { user => role },
           enabled_module_names: %w[work_package_tracking status_reporting])
  end
  let(:ready) { create(:status, system_key: StatusReporting::Workflow::READY, category: :in_progress) }
  let(:sent) { create(:closed_status, system_key: StatusReporting::Workflow::SENT) }
  let(:reporter) { user }
  let(:report) do
    create(:work_package,
           project:,
           type:,
           status: ready,
           reporter:,
           start_date: Date.new(2026, 12, 1),
           due_date: Date.new(2026, 12, 31))
  end
  let(:connection) do
    StatusReporting::Connection.create!(
      url: "https://target.example.com/team(ops)/openproject",
      name: "Receiving instance",
      client_id: "source-application",
      client_secret: "source-secret"
    )
  end
  let(:remote) { instance_double(StatusReporting::RemoteClient) }
  let(:service) { described_class.new(user:, work_package: report) }
  let(:receipt) { ServiceResult.success(result: { "workPackageId" => "17" }) }

  before do
    login_as(user)
    create(:status_transition, workflow: project.type_variant(type).workflow, role:, old_status: ready, new_status: sent)
    allow(StatusReporting::RemoteClient).to receive(:new).with(connection:, user:).and_return(remote)
    allow(remote).to receive(:post_report).and_return(receipt)
  end

  it "archives the exact bytes and confirms Sent through the automation", :aggregate_failures do
    automation = create(:automation, :with_button_trigger)
    automation.actions << Automations::Actions::SendStatusReport.new(values: [connection.id])
    expect(report.automations(user)).to include(automation)

    result = Automations::UpdateWorkPackageService.new(user:, action: automation).call(work_package: report)

    expect(result).to be_success
    delivery = StatusReporting::Delivery.archived.sole
    expect(remote).to have_received(:post_report).with(delivery.snapshot)
    expect(JSON.parse(delivery.snapshot)).to include(
      "deliveryId" => delivery.delivery_id,
      "report" => hash_including("reporter" => hash_including("id" => user.id.to_s), "revision" => 1)
    )
    expect(report.reload.status).to eq(sent)
    note = report.journals.pluck(:notes).grep(/delivered to Receiving instance/).sole
    expect(delivery.target_work_package_id).to eq(17)
    expect(note).to include("Status report was delivered to Receiving instance.")
    expect(note).to include(
      "[Open the report in the target system](<https://target.example.com/team(ops)/openproject/work_packages/17>)"
    )
    expect(note).to include("[Download the sent JSON](/status_reporting/deliveries/#{delivery.delivery_id})")
    expect(report.automations(user)).not_to include(automation)
  end

  it "reuses the same delivery ID and payload when the outcome of the first attempt is unknown", :aggregate_failures do
    allow(remote).to receive(:post_report).and_return(ServiceResult.failure(result: :unavailable, message: "Timeout"), receipt)
    initial = service.call(connection_id: connection.id)
    snapshot = StatusReporting::Delivery.sole.snapshot

    expect(initial).to be_failure
    expect(report.reload.status).to eq(ready)
    expect(StatusReporting::Delivery.archived).to be_empty

    expect(service.call(connection_id: connection.id)).to be_success
    expect(StatusReporting::Delivery.count).to eq(1)
    expect(remote).to have_received(:post_report).with(snapshot).twice
    expect(report.reload.status).to eq(sent)
  end

  it "keeps the previous snapshot and leaves a concurrently edited report Ready", :aggregate_failures do
    original = report.subject
    allow(remote).to receive(:post_report) do
      WorkPackage.find(report.id).update!(subject: "Changed during delivery")
      receipt
    end

    result = service.call(connection_id: connection.id)

    expect(result).to be_failure
    expect(report.reload.status).to eq(ready)
    first_delivery = StatusReporting::Delivery.archived.sole
    expect(JSON.parse(first_delivery.snapshot).dig("report", "title")).to eq(original)
    expect(report.journals.pluck(:notes).join).to include(first_delivery.delivery_id)

    allow(remote).to receive(:post_report).and_return(receipt)
    expect(service.call(connection_id: connection.id)).to be_success
    second_delivery = StatusReporting::Delivery.archived.order(:revision).last
    expect(second_delivery.revision).to eq(2)
    expect(JSON.parse(second_delivery.snapshot).dig("report", "title")).to eq("Changed during delivery")
    expect(report.reload.status).to eq(sent)
  end

  it "records a successful reply even if the first attempt to record the Activity fails", :aggregate_failures do
    note_service = instance_double(AddWorkPackageNoteService,
                                   call: ServiceResult.failure(errors: report.errors))
    allow(AddWorkPackageNoteService).to receive(:new).and_return(note_service)

    expect(service.call(connection_id: connection.id)).to be_failure
    expect(StatusReporting::Delivery.archived.sole).to be_acknowledged
    expect(report.reload.status).to eq(ready)

    allow(AddWorkPackageNoteService).to receive(:new).and_call_original
    expect(service.call(connection_id: connection.id)).to be_success
    expect(remote).to have_received(:post_report).once
    note = report.reload.journals.pluck(:notes).grep(/delivered to Receiving instance/).sole
    expect(note).to include("<#{connection.url}/work_packages/17>")
    expect(report.status).to eq(sent)
  end

  it "rejects a reply that cannot identify a target work package", :aggregate_failures do
    allow(remote).to receive(:post_report).and_return(ServiceResult.success(result: { "workPackageId" => "../settings" }))

    expect(service.call(connection_id: connection.id)).to be_failure
    expect(StatusReporting::Delivery.archived).to be_empty
    expect(report.reload.status).to eq(ready)
  end

  it "does not send if Status Reporting is disabled for the project", :aggregate_failures do
    project.update!(enabled_module_names: %w[work_package_tracking])

    expect(service).not_to be_available
    expect(service.call(connection_id: connection.id)).to be_failure
    expect(remote).not_to have_received(:post_report)
  end

  context "when the assigned reporter differs from the sender" do
    let(:reporter) { create(:user, member_with_permissions: { project => [:view_work_packages] }) }

    it "does not send the report" do
      result = service.call(connection_id: connection.id)

      expect(remote).not_to have_received(:post_report)
      expect(result).to be_failure
      expect(result.errors.full_messages).to include("Only the reporter assigned to this work package can send this report.")
    end
  end
end
