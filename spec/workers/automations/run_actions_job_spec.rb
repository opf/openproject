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

RSpec.describe Automations::RunActionsJob do
  subject(:perform) do
    described_class.new.perform(automation:, work_packages: [work_package], actor:, changes:, comment: nil, operation: :update)
  end

  let(:actor) { build_stubbed(:user) }
  let(:work_package) { build_stubbed(:work_package) }
  let(:changes) { { "status_id" => [1, 2] } }
  let(:action1) { instance_double(Automations::Actions::WorkPackageServiceAction, perform: nil) }
  let(:action2) { instance_double(Automations::Actions::WorkPackageServiceAction, perform: nil) }
  let(:automation) { instance_double(Automation, actions: [action1, action2]) }

  it "runs each action with a trigger context carrying the event details" do
    captured = nil
    allow(action1).to receive(:perform) { |context| captured = context }

    perform

    expect(action2).to have_received(:perform).with(an_instance_of(Automations::TriggerContext))
    expect(captured).to have_attributes(work_packages: [work_package], changes:, actor:, operation: :update)
  end

  it "runs the actions as the actor" do
    current_user_during_run = nil
    allow(action1).to receive(:perform) { current_user_during_run = User.current }

    perform

    expect(current_user_during_run).to eq(actor)
  end

  it "discards instead of raising when a referenced record is gone" do
    automation = create(:automation, :with_status_changed_trigger)
    gone_work_package = create(:work_package)
    clear_enqueued_jobs

    described_class.perform_later(automation:, work_packages: [gone_work_package], actor: create(:user),
                                  changes:, comment: nil, operation: :update)
    gone_work_package.destroy

    expect { perform_enqueued_jobs }.not_to raise_error
  end
end
