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
require_module_spec_helper

RSpec.describe ITSM::Adapters::ImapProbe do
  subject(:probe) { described_class.new(mail_server:, address: "203.0.113.10") }

  let(:mail_server) { build(:itsm_mail_server, :imap) }
  let(:capabilities) { %w[IMAP4REV1 AUTH=PLAIN] }
  let(:connect_result) { Dry::Monads::Success() }
  let(:client) do
    instance_double(ITSM::Adapters::ImapClient, connect: connect_result, close: nil,
                                                request: Dry::Monads::Success(capabilities))
  end

  before { allow(ITSM::Adapters::ImapClient).to receive(:new).and_return(client) }

  it "connects to the given address and returns the capabilities without logging in" do
    expect(probe.call).to eq(Dry::Monads::Success(capabilities))

    expect(ITSM::Adapters::ImapClient).to have_received(:new)
      .with(mail_server:, timeout: described_class::TIMEOUT, source: described_class)
    expect(client).to have_received(:connect).with(["203.0.113.10"])
    expect(client).to have_received(:close)
  end

  context "when connecting fails" do
    let(:connect_result) do
      Dry::Monads::Failure(SimpleError.new(source: described_class, code: :starttls_not_offered))
    end

    it "returns the failure and closes the connection" do
      expect(probe.call).to eq(connect_result)
      expect(client).not_to have_received(:request)
      expect(client).to have_received(:close)
    end
  end
end
