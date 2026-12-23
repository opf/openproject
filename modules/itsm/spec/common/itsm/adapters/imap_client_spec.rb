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

RSpec.describe ITSM::Adapters::ImapClient do
  subject(:client) { described_class.new(mail_server:, timeout: 1.minute, source: String) }

  let(:encryption) { "tls" }
  let(:mail_server) { build(:itsm_mail_server, :imap, encryption:) }
  let(:tls_options) { { min_version: OpenSSL::SSL::TLS1_2_VERSION } }
  let(:imap) do
    instance_double(Net::IMAP, capable?: true, starttls: nil, capabilities: %w[IMAP4REV1], logout: nil, disconnect: nil,
                               disconnected?: false)
  end

  before { allow(ITSM::Adapters::ImapConnection).to receive(:new).and_return(imap) }

  after { client.close }

  it "shows only the mail server when inspected" do
    client.connect(["203.0.113.10"])

    expect(client.inspect).to include("imap.example.com")
    expect(client.inspect).not_to include("@imap", "@deadline")
  end

  describe "#connect" do
    it "connects over TLS 1.2 or newer to the given addresses" do
      expect(client.connect(%w[203.0.113.10 203.0.113.11])).to be_success

      expect(ITSM::Adapters::ImapConnection).to have_received(:new)
        .with("imap.example.com", addresses: %w[203.0.113.10 203.0.113.11], port: 993, ssl: tls_options, open_timeout: 10)
      expect(imap).not_to have_received(:starttls)
    end

    context "with STARTTLS" do
      let(:encryption) { "starttls" }

      it "checks that the server offers STARTTLS and upgrades to TLS 1.2 or newer" do
        calls = []
        allow(imap).to receive(:capable?).with("STARTTLS") { calls << :capable? }
        allow(imap).to receive(:starttls).with(**tls_options) { calls << :starttls }

        expect(client.connect(["203.0.113.10"])).to be_success

        expect(ITSM::Adapters::ImapConnection).to have_received(:new)
          .with("imap.example.com", addresses: ["203.0.113.10"], port: 993, ssl: false, open_timeout: 10)
        expect(calls).to eq(%i[capable? starttls])
      end

      context "when the server does not offer STARTTLS" do
        before { allow(imap).to receive(:capable?).with("STARTTLS").and_return(false) }

        it "reports it without upgrading" do
          expect(client.connect(["203.0.113.10"]).failure).to have_attributes(code: :starttls_not_offered, source: String)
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
        expect(client.connect(["203.0.113.10"]).failure)
          .to have_attributes(code: :tls_failed, payload: "certificate verify failed (hostname mismatch)")
      end
    end

    context "when the server cannot be reached" do
      before { allow(ITSM::Adapters::ImapConnection).to receive(:new).and_raise(Errno::ECONNREFUSED) }

      it "reports the server as unreachable" do
        expect(client.connect(["203.0.113.10"]).failure.code).to eq(:unreachable)
      end
    end
  end

  describe "#request" do
    before { client.connect(["203.0.113.10"]) }

    it "yields the IMAP connection and wraps the value" do
      expect(client.request(&:capabilities)).to eq(Dry::Monads::Success(%w[IMAP4REV1]))
    end

    it "names the client's source when the request fails" do
      expect(client.request { raise IOError }.failure).to have_attributes(code: :unreachable, source: String)
    end

    it "names the given source when the request fails" do
      expect(client.request(source: Integer) { raise IOError }.failure.source).to eq(Integer)
    end

    context "when the server rejects the command" do
      let(:rejection) { Net::IMAP::TaggedResponse.new("RUBY0001", "BAD", Net::IMAP::ResponseText.new(nil, "Nope"), "") }

      it "reports a server error with the server's response" do
        result = client.request { raise Net::IMAP::BadResponseError.new(rejection) }

        expect(result.failure).to have_attributes(code: :server_error, payload: "Nope")
      end
    end
  end

  describe "#close" do
    it "logs out and disconnects" do
      client.connect(["203.0.113.10"])
      client.close

      expect(imap).to have_received(:logout)
      expect(imap).to have_received(:disconnect)
    end

    it "disconnects even when logging out fails" do
      allow(imap).to receive(:logout).and_raise(IOError)
      client.connect(["203.0.113.10"])
      client.close

      expect(imap).to have_received(:disconnect)
    end

    it "does nothing before connecting" do
      expect { client.close }.not_to raise_error
    end
  end

  context "when the server stops responding" do
    subject(:client) { described_class.new(mail_server:, timeout: 0.2, source: String) }

    let(:silent_server) { TCPServer.new("127.0.0.1", 0) }
    let(:accepted) { Queue.new }
    let(:mail_server) { build(:itsm_mail_server, :imap, host: "127.0.0.1", port: silent_server.addr[1], encryption: "starttls") }

    before do
      allow(ITSM::Adapters::ImapConnection).to receive(:new).and_call_original
      Thread.new { accepted << silent_server.accept.tap { it.write("* OK ready\r\n") } }
    end

    after do
      accepted.pop(timeout: 1)&.close
      silent_server.close
    end

    it "gives up after the timeout" do
      expect(client.connect(["127.0.0.1"]).failure.code).to eq(:timeout)
    end
  end
end
