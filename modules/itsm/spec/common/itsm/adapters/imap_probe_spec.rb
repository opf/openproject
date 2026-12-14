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

  let(:encryption) { "tls" }
  let(:mail_server) { build(:itsm_mail_server, :imap, encryption:) }
  let(:tls_options) { { min_version: OpenSSL::SSL::TLS1_2_VERSION } }
  let(:capabilities) { %w[IMAP4REV1 AUTH=PLAIN] }
  let(:imap) do
    instance_double(Net::IMAP, capabilities:, capable?: true, starttls: nil, logout: nil, disconnect: nil,
                               disconnected?: false)
  end

  before { allow(ITSM::Adapters::ImapConnection).to receive(:new).and_return(imap) }

  it "connects over TLS to the given address and returns the capabilities" do
    expect(probe.call).to eq(Dry::Monads::Success(capabilities))

    expect(ITSM::Adapters::ImapConnection).to have_received(:new)
      .with("imap.example.com", addresses: ["203.0.113.10"], port: 993, ssl: tls_options, open_timeout: 10)
    expect(imap).not_to have_received(:starttls)
  end

  it "logs out without logging in" do
    probe.call

    expect(imap).to have_received(:logout)
    expect(imap).to have_received(:disconnect)
  end

  context "with STARTTLS" do
    let(:encryption) { "starttls" }

    it "upgrades the connection to TLS 1.2 or newer before reading the capabilities" do
      calls = []
      allow(imap).to receive(:capable?).with("STARTTLS") { calls << :capable? }
      allow(imap).to receive(:starttls).with(**tls_options) { calls << :starttls }
      allow(imap).to receive(:capabilities) { (calls << :capabilities) && capabilities }

      expect(probe.call).to eq(Dry::Monads::Success(capabilities))

      expect(ITSM::Adapters::ImapConnection).to have_received(:new)
        .with("imap.example.com", addresses: ["203.0.113.10"], port: 993, ssl: false, open_timeout: 10)
      expect(calls).to eq(%i[capable? starttls capabilities])
    end

    context "when the server does not offer STARTTLS" do
      before { allow(imap).to receive(:capable?).with("STARTTLS").and_return(false) }

      it "reports it without upgrading" do
        expect(probe.call.failure.code).to eq(:starttls_not_offered)
        expect(imap).not_to have_received(:starttls)
      end
    end
  end

  context "when the TLS handshake fails" do
    before do
      allow(ITSM::Adapters::ImapConnection).to receive(:new)
        .and_raise(OpenSSL::SSL::SSLError, "certificate verify failed (hostname mismatch)")
    end

    it "reports the TLS failure with OpenSSL's message" do
      expect(probe.call.failure).to have_attributes(code: :tls_failed,
                                                    payload: "certificate verify failed (hostname mismatch)")
    end
  end

  context "when the server cannot be reached" do
    before { allow(ITSM::Adapters::ImapConnection).to receive(:new).and_raise(Errno::ECONNREFUSED) }

    it "reports the server as unreachable" do
      expect(probe.call.failure.code).to eq(:unreachable)
    end
  end

  context "when the server rejects a command" do
    let(:rejection) { Net::IMAP::TaggedResponse.new("RUBY0001", "BAD", Net::IMAP::ResponseText.new(nil, "Nope"), "") }

    before { allow(imap).to receive(:capabilities).and_raise(Net::IMAP::BadResponseError.new(rejection)) }

    it "reports a server error with the server's response" do
      expect(probe.call.failure).to have_attributes(code: :server_error, payload: "Nope")
    end
  end

  context "when the server stops responding" do
    let(:silent_server) { TCPServer.new("127.0.0.1", 0) }
    let(:accepted) { Queue.new }
    let(:mail_server) { build(:itsm_mail_server, :imap, host: "127.0.0.1", port: silent_server.addr[1], encryption: "starttls") }

    subject(:probe) { described_class.new(mail_server:, address: "127.0.0.1") }

    before do
      stub_const("#{described_class}::TIMEOUT", 0.2)
      allow(ITSM::Adapters::ImapConnection).to receive(:new).and_call_original
      Thread.new { accepted << silent_server.accept.tap { it.write("* OK ready\r\n") } }
    end

    after do
      accepted.pop(timeout: 1)&.close
      silent_server.close
    end

    it "gives up after the probe timeout" do
      expect(probe.call.failure.code).to eq(:timeout)
    end
  end
end
