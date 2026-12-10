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

RSpec.describe WorkPackages::CommentChannels do
  let(:work_package) { build_stubbed(:work_package) }
  let(:user) { build_stubbed(:user) }
  let(:journal) { build_stubbed(:work_package_journal) }
  let(:delivery) { WorkPackages::CommentDelivery.new(state: :delivered, label: "Sent by letter", icon: :mail) }
  let(:redeliverable) { true }
  let(:channel) do
    instance_double(WorkPackages::CommentChannel,
                    key: "letter",
                    available?: true,
                    delivery:,
                    redeliverable?: redeliverable,
                    delivery_changed_journal_ids: [1, 2])
  end
  let(:other_channel) do
    instance_double(WorkPackages::CommentChannel,
                    key: "fax",
                    available?: false,
                    delivery: nil,
                    redeliverable?: false,
                    delivery_changed_journal_ids: [2, 3])
  end

  before do
    allow(described_class).to receive(:registry).and_return({})

    described_class.register(channel)
    described_class.register(other_channel)
  end

  describe ".register" do
    let(:internal_channel) { instance_double(WorkPackages::CommentChannel, key: :internal) }

    it "rejects a channel that would replace a built-in comment audience" do
      expect { described_class.register(internal_channel) }.to raise_error(ArgumentError, /internal/)
      expect(described_class.find("internal")).to be_nil
    end
  end

  describe ".find" do
    it "finds a channel by its key" do
      expect(described_class.find("letter")).to eq(channel)
      expect(described_class.find(:fax)).to eq(other_channel)
    end

    it "finds nothing for an unknown or missing key" do
      expect(described_class.find("pigeon")).to be_nil
      expect(described_class.find(nil)).to be_nil
    end
  end

  describe ".available_for" do
    it "returns the channels available for the work package and the user" do
      expect(described_class.available_for(work_package:, user:)).to eq([channel])
      expect(other_channel).to have_received(:available?).with(work_package:, user:)
    end
  end

  describe ".delivery" do
    it "returns how the journal was delivered" do
      expect(described_class.delivery(journal)).to eq(delivery)
    end

    context "when no channel delivered the journal" do
      let(:delivery) { nil }

      it "returns nothing" do
        expect(described_class.delivery(journal)).to be_nil
      end
    end
  end

  describe ".redeliverable" do
    it "returns the channel that can send the journal again for the user" do
      expect(described_class.redeliverable(journal, user:)).to eq(channel)
      expect(channel).to have_received(:redeliverable?).with(journal, user:)
    end

    context "when no channel can send it again" do
      let(:redeliverable) { false }

      it "returns nothing" do
        expect(described_class.redeliverable(journal, user:)).to be_nil
      end
    end
  end

  describe ".delivery_changed_journal_ids" do
    it "collects the journals of all channels" do
      expect(described_class.delivery_changed_journal_ids(work_package:, since: 1.minute.ago)).to contain_exactly(1, 2, 3)
    end
  end
end
