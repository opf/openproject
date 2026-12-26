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

RSpec.describe ITSM::OutboundEmails::QueueReplyService,
               with_flag: { helpdesk: true },
               with_settings: { helpdesk_enabled: true } do
  subject(:result) { described_class.new.call(journal:) }

  let(:project) { create(:project, enabled_module_names: %i[work_package_tracking helpdesk]) }
  let(:work_package) { create(:work_package, project:) }
  let(:journal) { create(:work_package_journal, journable: work_package, notes: "We replaced the toner.", version: 2) }
  let(:thread) { create(:itsm_email_thread, work_package:) }

  let!(:request) { create(:itsm_email_message, thread:, message_id: "request@customer.example") }
  let!(:outgoing_mailbox) { create(:itsm_outgoing_mailbox, project:, sender_email: "support@example.com") }

  it "stores the reply as queued without sending it" do
    expect(result).to be_success
    expect(result.result).to have_attributes(journal:, direction: "outbound", status: "queued",
                                             from_address: "support@example.com", in_reply_to: "request@customer.example")
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  context "when the reply was already sent" do
    let!(:sent_reply) do
      create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "sent", from_address: "support@example.com")
    end

    it "returns it without queuing another one" do
      expect(result.result).to eq(sent_reply)
      expect(ITSM::EmailMessage.replies_to(journal)).to contain_exactly(sent_reply)
    end
  end

  context "when an earlier try could not be sent" do
    let!(:failed_reply) do
      create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "failed", from_address: "support@example.com")
    end

    it "queues the same email again" do
      expect(result.result).to eq(failed_reply)
      expect(failed_reply.reload).to be_queued
    end
  end

  context "when the project has no outgoing mailbox" do
    let!(:outgoing_mailbox) { nil }

    it "queues nothing" do
      expect(result.errors.symbols_for(:base)).to eq([:no_outgoing_mailbox])
      expect(ITSM::EmailMessage.replies_to(journal)).to be_empty
    end
  end
end
