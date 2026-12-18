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

RSpec.describe ITSM::Adapters::Validators::ImapConnectionValidator do
  subject(:results) { described_class.call(mail_server).results.map { [it.key, it.state, it.code] } }

  let(:encryption) { "tls" }
  let(:mail_server) { build(:itsm_mail_server, :imap, encryption:) }
  let(:addresses) { [IPAddr.new("203.0.113.10")] }
  let(:capabilities) { %w[IMAP4REV1 AUTH=PLAIN] }
  let(:probe_result) { Dry::Monads::Success(capabilities) }
  let(:probe) { instance_double(ITSM::Adapters::ImapProbe, call: probe_result) }

  before do
    with_ssrf_ip_allowlist(%w[203.0.113.10 203.0.113.11])
    allow(OpenProject::SsrfProtection).to receive(:resolver).and_return(->(_host) { addresses })
    allow(Socket).to receive(:tcp).and_return(true)
    allow(ITSM::Adapters::ImapProbe).to receive(:new).and_return(probe)
  end

  def probe_failure(code, payload = nil)
    Dry::Monads::Failure(SimpleError.new(source: ITSM::Adapters::ImapProbe, code:, payload:))
  end

  it "passes all checks for a reachable server that allows password login" do
    expect(results).to eq([
                            [:name_resolved, :success, nil],
                            [:address_allowed, :success, nil],
                            [:port_reachable, :success, nil],
                            [:tls_established, :success, nil],
                            [:password_login_offered, :success, nil]
                          ])
    expect(Socket).to have_received(:tcp).with("203.0.113.10", 993, connect_timeout: 10)
    expect(ITSM::Adapters::ImapProbe).to have_received(:new).with(mail_server:, address: "203.0.113.10")
  end

  context "when the server does not offer STARTTLS" do
    let(:encryption) { "starttls" }
    let(:probe_result) { probe_failure(:starttls_not_offered) }

    it "fails the encryption check and skips the rest" do
      expect(results.last(2)).to eq([
                                      %i[tls_established failure starttls_not_offered],
                                      [:password_login_offered, :skipped, nil]
                                    ])
    end
  end

  context "when the encrypted connection cannot be established" do
    let(:probe_result) { probe_failure(:tls_failed, "certificate verify failed (hostname mismatch)") }

    it "fails the encryption check with OpenSSL's message" do
      result = described_class.call(mail_server).results.find { it.key == :tls_established }

      expect(result).to have_attributes(state: :failure, code: :tls_failed,
                                        context: { message: "certificate verify failed (hostname mismatch)" })
    end
  end

  context "when the probe times out" do
    let(:probe_result) { probe_failure(:timeout) }

    it "fails the encryption check" do
      expect(results).to include(%i[tls_established failure timeout])
    end
  end

  context "when the host name cannot be resolved" do
    let(:addresses) { [] }

    it "fails the first check and skips the rest" do
      expect(results.first(2)).to eq([%i[name_resolved failure name_not_resolved], [:address_allowed, :skipped, nil]])
      expect(results.drop(1).map(&:second)).to all(eq(:skipped))
      expect(Socket).not_to have_received(:tcp)
    end
  end

  context "when the host resolves to a private address", with_ssrf_ip_allowlist: [] do
    let(:addresses) { [IPAddr.new("203.0.113.10"), IPAddr.new("10.0.0.5")] }

    it "fails naming the blocked address" do
      group = described_class.call(mail_server)
      result = group.results.find { it.key == :address_allowed }

      expect(result).to have_attributes(state: :failure, code: :address_not_allowed, context: { address: "10.0.0.5" })
      expect(Socket).not_to have_received(:tcp)
    end
  end

  context "when the port cannot be reached" do
    before { allow(Socket).to receive(:tcp).and_raise(Errno::ECONNREFUSED) }

    it "fails the port check and does not probe the server" do
      expect(results).to include(%i[port_reachable failure connection_failed])
      expect(ITSM::Adapters::ImapProbe).not_to have_received(:new)
    end
  end

  context "when connecting to the port times out" do
    before { allow(Socket).to receive(:tcp).and_raise(IO::TimeoutError) }

    it "reports the timeout" do
      expect(results).to include(%i[port_reachable failure connection_timeout])
    end
  end

  context "when only a later address is reachable" do
    let(:addresses) { [IPAddr.new("203.0.113.10"), IPAddr.new("203.0.113.11")] }

    before { allow(Socket).to receive(:tcp).with("203.0.113.10", any_args).and_raise(Errno::EHOSTUNREACH) }

    it "probes the reachable address" do
      expect(results).to include([:port_reachable, :success, nil])
      expect(ITSM::Adapters::ImapProbe).to have_received(:new).with(mail_server:, address: "203.0.113.11")
    end
  end

  context "when the server disables LOGIN and offers OAuth" do
    let(:capabilities) { %w[IMAP4REV1 AUTH=XOAUTH2 LOGINDISABLED] }

    it "fails because only OAuth is offered" do
      expect(results.last).to eq(%i[password_login_offered failure oauth_only])
    end
  end

  context "when the server disables LOGIN without offering OAuth" do
    let(:capabilities) { %w[IMAP4REV1 LOGINDISABLED] }

    it "fails the login check" do
      expect(results.last).to eq(%i[password_login_offered failure password_login_not_offered])
    end
  end
end
