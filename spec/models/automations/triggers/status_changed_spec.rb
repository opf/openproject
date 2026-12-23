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

RSpec.describe Automations::Triggers::StatusChanged do
  subject(:trigger) { described_class.new }

  let(:work_package) { build_stubbed(:work_package) }
  let(:changes) { { "status_id" => [1, 2] } }
  let(:context) do
    Automations::TriggerContext.new(work_packages: [work_package], changes:, comment: nil, actor: nil, operation: :update)
  end

  describe ".watches" do
    it "watches the status" do
      expect(described_class.watches).to eq([:status_id])
    end
  end

  describe ".configurable_in_form?" do
    it "cannot be configured in the automations form yet" do
      expect(described_class).not_to be_configurable_in_form
    end
  end

  describe "#matched_by?" do
    context "when the status changed from an existing value" do
      it "matches" do
        expect(trigger).to be_matched_by(context)
      end
    end

    context "when the status is set for the first time (creation)" do
      let(:changes) { { "status_id" => [nil, 1] } }

      it "does not match" do
        expect(trigger).not_to be_matched_by(context)
      end
    end

    context "when the status did not change" do
      let(:changes) { { "subject" => ["Old", "New"] } }

      it "does not match" do
        expect(trigger).not_to be_matched_by(context)
      end
    end
  end

  describe "#candidate_work_packages" do
    context "when it matches" do
      it "presents the changed work package" do
        expect(trigger.candidate_work_packages(context)).to eq([work_package])
      end
    end

    context "when it does not match" do
      let(:changes) { { "status_id" => [nil, 1] } }

      it "presents nothing" do
        expect(trigger.candidate_work_packages(context)).to eq([])
      end
    end
  end
end
