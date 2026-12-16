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
  let(:type) { create(:type, name: "Status report") }
  let(:project) { create(:project, types: [type]) }
  let(:user) do
    create(:user, member_with_permissions: { project => %i[view_work_packages edit_work_packages export_work_packages] })
  end
  let(:reporter) { user }
  let(:recorder) { create(:work_package_custom_field, name: "Reporter", field_format: "user", is_for_all: true) }
  let(:revision) { create(:work_package_custom_field, name: "Revision", field_format: "int", is_for_all: true) }
  let(:report) do
    create(:work_package,
           project:,
           type:,
           start_date: Date.new(2026, 12, 1),
           due_date: Date.new(2026, 12, 31),
           custom_values: { revision.id => 2, recorder.id => reporter.id })
  end
  let(:connection) do
    StatusReporting::Connection.create!(
      url: "https://target.example.com",
      name: "Receiving instance",
      client_id: "source-application",
      client_secret: "source-secret"
    )
  end
  let(:remote) { instance_double(StatusReporting::RemoteClient) }
  let(:service) { described_class.new(user:, work_package: report) }

  before do
    login_as(user)
    variant = type.default_variant
    reporting_fields = [revision.attribute_name, recorder.attribute_name]
    variant.attribute_groups = variant.default_attribute_groups + [["Reporting", reporting_fields]]
    variant.pdf_export_templates.toggle("status_report")
    variant.pdf_export_templates.update_settings(
      "status_report",
      revision_custom_field_id: revision.id,
      reporter_custom_field_id: recorder.id
    )
    variant.save!

    allow(StatusReporting::RemoteClient).to receive(:new).with(connection:, user:).and_return(remote)
    allow(remote).to receive(:post_report).and_return(ServiceResult.success(result: { "workPackageId" => "17" }))
  end

  it "sends the selected reporter and revision and records a single source activity on retry" do
    2.times { expect(service.call(connection_id: connection.id)).to be_success }

    expect(remote).to have_received(:post_report).with(
      hash_including(format: "openreport", report: hash_including(reporter: hash_including(id: user.id.to_s), revision: 2))
    ).twice

    expect(report.journals.reload.pluck(:notes).grep(/delivered to Receiving instance/)).to contain_exactly(
      "Status report revision 2 was delivered to Receiving instance."
    )
  end

  it "leaves the activity unchanged if the target rejects the report" do
    allow(remote).to receive(:post_report).and_return(ServiceResult.failure(message: "Missing target permission"))

    expect { service.call(connection_id: connection.id) }.not_to change { report.journals.count }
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
