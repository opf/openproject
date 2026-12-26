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

RSpec.describe StatusReporting::RunReceiveAutomationsService, with_ee: %i[custom_actions] do
  let(:type) { create(:type, name: Type::STATUS_REPORT_NAME, system_key: Type::STATUS_REPORT_KEY) }
  let(:role) { create(:project_role, permissions: %i[view_work_packages edit_work_packages]) }
  let(:user) { create(:user) }
  let(:project) do
    create(:project,
           types: [type],
           member_with_roles: { user => role },
           enabled_module_names: %w[work_package_tracking status_reporting])
  end
  let(:incoming) { create(:status, name: "Incoming") }
  let(:review) { create(:status, name: "Review") }
  let(:processed) { create(:status, name: "Processed") }
  let(:workflow) { project.type_variant(type).workflow }
  let(:report) { create(:work_package, project:, type:, status: incoming, reporter: user) }
  let(:service) { described_class.new(user:) }
  let(:received) { Automations::Triggers::StatusReportReceived }
  let(:updated) { Automations::Triggers::StatusReportUpdated }

  it "runs received automations in order, evaluating conditions after each change", :aggregate_failures do
    transition(incoming, review)
    transition(review, processed)
    make_automation(trigger: received, target: review, from: incoming)
    make_automation(trigger: received, target: processed, from: review)
    make_automation(trigger: updated, target: incoming)

    expect(service.call(work_package: report, created: true)).to eq(report)
    expect(report.reload.status).to eq(processed)
    expect(report.journals.last.user).to eq(user)
  end

  it "uses only the updated trigger for a later accepted delivery" do
    transition(incoming, review)
    transition(incoming, processed)
    make_automation(trigger: received, target: review)
    make_automation(trigger: updated, target: processed)

    expect { service.call(work_package: report, created: false) }
      .to change { report.reload.status }.from(incoming).to(processed)
  end

  it "keeps inbound automations out of the manual button list", :aggregate_failures do
    transition(incoming, processed)
    make_automation(trigger: received, target: review, from: review)
    make_automation(trigger: updated, target: review)
    button = create(:automation, :with_button_trigger, actions: [status_action(processed)])

    expect(report.automations(user)).to contain_exactly(button)
    expect { service.call(work_package: report, created: true) }.not_to change { report.reload.status }
  end

  it "does not forward reports through an inbound automation", :aggregate_failures do
    transition(incoming, review)
    automation = make_automation(trigger: received, target: review)
    automation.actions << Automations::Actions::SendStatusReport.new(values: [1])

    expect { service.call(work_package: report, created: true) }.not_to change { report.reload.status }
  end

  it "rolls back a failed automation and continues with subsequent matches", :aggregate_failures do
    transition(incoming, processed)
    failing = make_automation(trigger: received, target: review)
    make_automation(trigger: received, target: processed, from: incoming)
    update_service = instance_double(Automations::UpdateWorkPackageService)
    stub_partial_update(failing, update_service)
    original_subject = report.subject

    expect(service.call(work_package: report, created: true)).to eq(report)
    expect(report.reload).to have_attributes(subject: original_subject, status: processed)
  end

  context "without the enterprise automation feature", with_ee: [] do
    it "does not run automations for a newly received report" do
      transition(incoming, review)
      make_automation(trigger: received, target: review)

      expect { service.call(work_package: report, created: true) }.not_to change { report.reload.status }
    end
  end

  def make_automation(trigger:, target:, from: nil)
    conditions = from ? [Automations::Conditions::Status.new([from.id])] : []
    create(:automation, triggers: [trigger.new], actions: [status_action(target)], conditions:)
  end

  def transition(from, to)
    create(:status_transition, workflow:, role:, old_status: from, new_status: to)
  end

  def status_action(status)
    Automations::Actions::Status.new(values: [status.id])
  end

  def stub_partial_update(failing, update_service)
    allow(Automations::UpdateWorkPackageService).to receive(:new).and_call_original
    allow(Automations::UpdateWorkPackageService).to receive(:new).with(action: failing, user:).and_return(update_service)
    allow(update_service).to receive(:call).with(work_package: report) do
      report.update!(subject: "Uncommitted subject change")
      ServiceResult.failure(result: report)
    end
  end
end
