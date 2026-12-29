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

RSpec.describe OpenProject::Logging::LogDelegator do
  let(:handler) { instance_spy(Proc) }

  before do
    allow(described_class).to receive(:registered_handlers).and_return(test: handler)
  end

  it "logs a message given as argument" do
    described_class.info("plain message")

    expect(handler).to have_received(:call).with("plain message", hash_including(level: :info))
  end

  context "with a block" do
    it "logs the block's result when the level is enabled" do
      allow(Rails.logger).to receive(:info?).and_return(true)

      described_class.info { "block message" }

      expect(handler).to have_received(:call).with("block message", hash_including(level: :info))
    end

    it "does not evaluate the block when the level is disabled" do
      allow(Rails.logger).to receive(:debug?).and_return(false)

      expect { |block| described_class.debug(&block) }.not_to yield_control
      expect(handler).not_to have_received(:call)
    end

    it "evaluates the block for an exception even when the level is disabled" do
      allow(Rails.logger).to receive(:debug?).and_return(false)
      error = StandardError.new("boom")

      described_class.debug(exception: error) { "block message" }

      expect(handler).to have_received(:call).with("block message", hash_including(exception: error))
    end

    it "does not raise when the block raises" do
      allow(Rails.logger).to receive(:info?).and_return(true)

      expect { described_class.info { raise "broken block" } }.not_to raise_error
      expect(handler).not_to have_received(:call)
    end
  end
end
