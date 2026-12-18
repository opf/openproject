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

RSpec.describe ITSM::Adapters::SmtpProbe do
  subject(:probe) { described_class.new(mail_server:, address: "203.0.113.10") }

  let(:encryption) { "starttls" }
  let(:mail_server) { build(:itsm_mail_server, :smtp, encryption:) }
  let(:smtp) do
    instance_double(Net::SMTP, "open_timeout=": nil, "read_timeout=": nil, capable_auth_types: %w[PLAIN LOGIN])
  end

  before do
    allow(Net::SMTP).to receive(:new).and_return(smtp)
    allow(smtp).to receive(:start).and_yield(smtp)
  end

  it "requires STARTTLS, verifies the certificate against the host name and returns the auth types" do
    expect(probe.call).to eq(Dry::Monads::Success(%w[PLAIN LOGIN]))

    expect(Net::SMTP).to have_received(:new)
      .with("203.0.113.10", 587, tls: false, starttls: :always, tls_hostname: "smtp.example.com",
                                 ssl_context_params: { min_version: OpenSSL::SSL::TLS1_2_VERSION })
    expect(smtp).to have_received(:start).with(no_args)
  end

  it "limits connecting and reading to the mail server timeout" do
    probe.call

    expect(smtp).to have_received(:open_timeout=).with(10)
    expect(smtp).to have_received(:read_timeout=).with(10)
  end

  context "with implicit TLS" do
    let(:encryption) { "tls" }

    it "connects over TLS without STARTTLS" do
      probe.call

      expect(Net::SMTP).to have_received(:new).with("203.0.113.10", 587, hash_including(tls: true, starttls: false))
    end
  end

  {
    Net::SMTPUnsupportedCommand.new("STARTTLS is not supported on this server") => :starttls_not_offered,
    Net::OpenTimeout.new => :timeout,
    Net::ReadTimeout.new => :timeout,
    OpenSSL::SSL::SSLError.new("certificate verify failed") => :tls_failed,
    Errno::ECONNRESET.new => :unreachable,
    Net::SMTPServerBusy.new(Net::SMTP::Response.parse("421 4.3.2 try again later")) => :server_error
  }.each do |error, code|
    context "when #{error.class} is raised" do
      before { allow(smtp).to receive(:start).and_raise(error) }

      it "reports #{code}" do
        expect(probe.call.failure.code).to eq(code)
      end
    end
  end
end
