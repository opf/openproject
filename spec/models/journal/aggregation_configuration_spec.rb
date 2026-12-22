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

RSpec.describe Journal::AggregationConfiguration do
  describe ".with" do
    it "raises ArgumentError for invalid modes" do
      expect { described_class.with(:invalid) { nil } }.to raise_error(ArgumentError, /Invalid mode/)
    end

    it "accepts :from_first mode" do
      expect { described_class.with(:from_first) { nil } }.not_to raise_error
    end

    it "accepts :to_last mode" do
      expect { described_class.with(:to_last) { nil } }.not_to raise_error
    end

    it "sets the mode within the block for :from_first" do
      described_class.with(:from_first) do
        expect(described_class.mode).to eq(:from_first)
        expect(described_class.merge_from_first?).to be true
        expect(described_class.merge_to_last?).to be false
        expect(described_class.merging?).to be true
      end
    end

    it "sets the mode within the block for :to_last" do
      described_class.with(:to_last) do
        expect(described_class.mode).to eq(:to_last)
        expect(described_class.merge_from_first?).to be false
        expect(described_class.merge_to_last?).to be true
        expect(described_class.merging?).to be true
      end
    end

    it "resets the mode after the block" do
      described_class.with(:from_first) { nil }

      expect(described_class.mode).to be_nil
      expect(described_class.merging?).to be false
    end

    context "with nested calls" do
      let(:logged_messages) { [] }

      before do
        allow(Rails.logger).to receive(:debug) { |&block| logged_messages << block.call }
      end

      it "keeps the outer mode and logs a warning for different inner mode" do
        described_class.with(:from_first) do
          described_class.with(:to_last) do
            expect(described_class.mode).to eq(:from_first)
          end
        end

        expect(logged_messages).to include(
          "Ignoring setting journal aggregation configuration to 'to_last' " \
          "as a parent block already set it to from_first"
        )
      end

      it "does not log a warning when inner mode matches outer mode" do
        described_class.with(:from_first) do
          described_class.with(:from_first) do
            expect(described_class.mode).to eq(:from_first)
          end
        end

        expect(logged_messages).to be_empty
      end
    end
  end
end
