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

RSpec.describe Automations::EventDispatchService do
  subject(:call) { described_class.new(work_package:, changes:, user:).call }

  let(:user) { build_stubbed(:user) }
  let(:work_package) { build_stubbed(:work_package) }
  let(:changes) { { "status_id" => [1, 2] } }

  before do
    allow(Automations::RunActionsJob).to receive(:perform_later)
  end

  context "with a status-changed automation" do
    let!(:automation) { create(:automation, :with_status_changed_trigger) }

    it "enqueues a RunActionsJob for the changed work package" do
      call

      expect(Automations::RunActionsJob)
        .to have_received(:perform_later)
        .with(automation:, work_packages: [work_package], actor: user, changes:, comment: nil, operation: :update)
    end

    context "when the status is set for the first time (creation)" do
      let(:changes) { { "status_id" => [nil, 1] } }

      it "does not enqueue" do
        call

        expect(Automations::RunActionsJob).not_to have_received(:perform_later)
      end
    end

    context "when the change touches no watched attribute" do
      let(:changes) { { "subject" => ["Old", "New"] } }

      it "does not enqueue" do
        call

        expect(Automations::RunActionsJob).not_to have_received(:perform_later)
      end
    end

    context "when journal event callbacks are suppressed" do
      it "does not enqueue" do
        Journal::EventConfiguration.with(false) { call }

        expect(Automations::RunActionsJob).not_to have_received(:perform_later)
      end
    end

    context "when a condition is not fulfilled" do
      before { automation.status_conditions << create(:status) }

      it "does not enqueue" do
        call

        expect(Automations::RunActionsJob).not_to have_received(:perform_later)
      end
    end
  end

  context "without any status-changed automation" do
    it "does not enqueue" do
      call

      expect(Automations::RunActionsJob).not_to have_received(:perform_later)
    end
  end
end
