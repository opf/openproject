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

RSpec.describe ITSM::OutboundEmails::ReplyFailure do
  subject(:reason) { described_class.reason(error_message) }

  context "when a recipient was rejected" do
    let(:error_message) { "550 5.1.1 <colleague@customer.example>: Recipient address rejected: User unknown\n" }

    it { is_expected.to eq("The mail server rejected colleague@customer.example.") }
  end

  context "when a recipient was rejected without naming the address" do
    let(:error_message) { "550-5.1.1 The email account that you tried to reach does not exist." }

    it { is_expected.to eq("The mail server rejected a recipient's address.") }
  end

  context "when a recipient was rejected without an enhanced status code" do
    let(:error_message) { "553 sorry, colleague@customer.example is not allowed" }

    it { is_expected.to eq("The mail server rejected colleague@customer.example.") }
  end

  context "when the email is too large" do
    let(:error_message) { "552 5.3.4 Message size exceeds fixed limit" }

    it { is_expected.to eq("The email is too large for the mail server. Reply with fewer files.") }
  end

  context "when the mailbox's login was refused" do
    let(:error_message) { "535 5.7.8 Error: authentication failed" }

    it { is_expected.to eq("The outgoing mailbox isn't working. Ask an administrator to check the help desk settings.") }
  end

  context "when the email was refused by policy" do
    let(:error_message) { "550 5.7.1 Message rejected as spam" }

    it { is_expected.to start_with("The outgoing mailbox isn't working.") }
  end

  context "when the server could not be reached until the last attempt" do
    let(:error_message) { "Connection refused - connect(2) for 203.0.113.10:587" }

    it { is_expected.to start_with("The outgoing mailbox isn't working.") }
  end

  %w[unreachable no_outgoing_mailbox address_not_allowed].each do |code|
    context "with the #{code} error" do
      let(:error_message) { code }

      it { is_expected.to start_with("The outgoing mailbox isn't working.") }
    end
  end

  context "when all recipients' domains are blocked" do
    let(:error_message) { "not_delivered" }

    it { is_expected.to eq("Emails to the recipients' domains are blocked. Ask an administrator.") }
  end

  context "when replying was no longer possible" do
    let(:error_message) { "not_available" }

    it { is_expected.to eq("Replying is no longer possible for this work package.") }
  end

  context "with an unexpected error" do
    let(:error_message) { "unexpected_error" }

    it { is_expected.to eq("An unexpected error occurred. Ask an administrator.") }
  end

  context "with another answer of the mail server" do
    let(:error_message) { "554 5.0.0 Transaction failed" }

    it { is_expected.to eq("An unexpected error occurred. Ask an administrator.") }
  end

  context "without an error" do
    let(:error_message) { nil }

    it { is_expected.to be_nil }
  end
end
