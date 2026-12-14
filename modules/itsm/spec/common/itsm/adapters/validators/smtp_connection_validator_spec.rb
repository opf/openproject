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

RSpec.describe ITSM::Adapters::Validators::SmtpConnectionValidator do
  subject(:login_result) { described_class.call(mail_server).results.last }

  let(:mail_server) { build(:itsm_mail_server, :smtp) }
  let(:auth_types) { %w[PLAIN LOGIN] }
  let(:probe) { instance_double(ITSM::Adapters::SmtpProbe, call: Dry::Monads::Success(auth_types)) }

  before do
    with_ssrf_ip_allowlist(["203.0.113.10"])
    allow(OpenProject::SsrfProtection).to receive(:resolver).and_return(->(_host) { [IPAddr.new("203.0.113.10")] })
    allow(Socket).to receive(:tcp).and_return(true)
    allow(ITSM::Adapters::SmtpProbe).to receive(:new).and_return(probe)
  end

  it "passes when the server offers PLAIN" do
    expect(login_result).to have_attributes(key: :password_login_offered, state: :success)
    expect(ITSM::Adapters::SmtpProbe).to have_received(:new).with(mail_server:, address: "203.0.113.10")
  end

  context "when the server offers LOGIN and OAuth but not PLAIN" do
    let(:auth_types) { %w[LOGIN XOAUTH2] }

    it "fails because only OAuth is offered" do
      expect(login_result).to have_attributes(state: :failure, code: :oauth_only)
    end
  end

  context "when the server offers no authentication" do
    let(:auth_types) { [] }

    it "fails the login check" do
      expect(login_result).to have_attributes(state: :failure, code: :password_login_not_offered)
    end
  end
end
