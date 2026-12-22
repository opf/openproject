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

RSpec.describe ITSM::OutboundEmails::SendReplyService,
               with_flag: { helpdesk: true },
               with_settings: { helpdesk_enabled: true } do
  subject(:result) { described_class.new.call(journal:, sender_id: sender.id) }

  let(:project) { create(:project, enabled_module_names: %i[work_package_tracking helpdesk]) }
  let(:user) { create(:user, member_with_permissions: { project => %i[view_work_packages add_work_package_comments] }) }
  let(:sender) { user }
  let(:work_package) { create(:work_package, project:, subject: "Printer is broken") }
  let(:journal) do
    create(:work_package_journal, journable: work_package, user:, audience: :email_reply, notes: "We replaced the toner.",
                                  version: 2)
  end
  let(:thread) { create(:itsm_email_thread, work_package:, recipients: ["colleague@customer.example"]) }
  let(:delivered) { ActionMailer::Base.deliveries.last }
  let(:sent_message) { result.result }
  let(:delivery_entries) do
    result
    work_package.journals.reload.select { it.cause["type"] == Journal::CausedByCommentDelivery::TYPE }
  end

  let!(:request) { create(:itsm_email_message, thread:, message_id: "request@customer.example") }
  let!(:outgoing_mailbox) do
    create(:itsm_outgoing_mailbox, project:, sender_email: "support@example.com", sender_name: "Support")
  end

  before do
    with_ssrf_ip_allowlist(%w[203.0.113.10])
    allow(OpenProject::SsrfProtection).to receive(:resolver).and_return(->(_host) { [IPAddr.new("203.0.113.10")] })
    allow(ITSM::HelpdeskMailer).to receive(:mailbox_delivery_method).and_return(:test)
  end

  it "sends the comment to the requester and the recipients as a reply to the request" do
    expect(result).to be_success
    expect(delivered).to have_attributes(from: ["support@example.com"],
                                         to: ["requester@customer.example"],
                                         cc: ["colleague@customer.example"],
                                         subject: "[#{work_package.formatted_id}] Printer is broken",
                                         in_reply_to: "request@customer.example")
    expect(delivered.body.encoded).to include("We replaced the toner.")
  end

  it "stores the sent email for the comment" do
    expect(sent_message).to have_attributes(thread:,
                                            journal:,
                                            direction: "outbound",
                                            status: "sent",
                                            message_id: delivered.message_id)
  end

  it "adds nothing to the activity" do
    expect(delivery_entries).to be_empty
  end

  context "when the reply was already sent" do
    let!(:reply) do
      create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "sent", from_address: "support@example.com")
    end

    it "returns it without sending another one" do
      expect(result).to be_success
      expect(sent_message).to eq(reply)
      expect(ActionMailer::Base.deliveries).to be_empty
    end
  end

  context "when an earlier try could not be sent" do
    let!(:failed_reply) do
      create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "failed", from_address: "support@example.com")
    end

    it "sends the same email again" do
      expect(result).to be_success
      expect(sent_message).to eq(failed_reply)
      expect(delivered.message_id).to eq(failed_reply.message_id)
    end
  end

  context "when the confirmation of the request could not be sent" do
    let!(:failed_confirmation) do
      create(:itsm_email_message, thread:, direction: "outbound", status: "failed", from_address: "support@example.com")
    end

    it "sends the reply as an email of its own" do
      expect(result).to be_success
      expect(sent_message).not_to eq(failed_confirmation)
      expect(failed_confirmation.reload).to have_attributes(status: "failed", journal: nil)
    end
  end

  context "when the work package no longer has an email thread" do
    before { ITSM::EmailThread.delete_all }

    it "sends nothing and says why" do
      expect(result).to be_failure
      expect(result.errors.symbols_for(:base)).to eq([:not_available])
      expect(ActionMailer::Base.deliveries).to be_empty
    end
  end

  context "when replying is no longer possible" do
    let!(:queued_reply) do
      create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "queued", from_address: "support@example.com")
    end

    before { project.enabled_module_names -= %w[helpdesk] }

    it "sends nothing and marks the queued reply as not sent" do
      expect(result).to be_failure
      expect(result.errors.symbols_for(:base)).to eq([:not_available])
      expect(queued_reply.reload).to have_attributes(status: "failed", error_code: "not_available")
      expect(ActionMailer::Base.deliveries).to be_empty
    end
  end

  context "when someone else sends the reply again" do
    let(:sender) { create(:user, member_with_permissions: { project => %i[view_work_packages add_work_package_comments] }) }

    before { Member.where(principal: user).destroy_all }

    it "sends it, even when the author can't reply anymore" do
      expect(result).to be_success
      expect(delivered.to).to eq(["requester@customer.example"])
    end

    context "when they can't reply" do
      let(:sender) { create(:user) }

      it "sends nothing" do
        expect(result.errors.symbols_for(:base)).to eq([:not_available])
      end
    end

    context "when they were deleted in the meantime" do
      before { allow(User).to receive(:find_by).with(id: sender.id).and_return(nil) }

      it "sends nothing" do
        expect(result.errors.symbols_for(:base)).to eq([:not_available])
      end
    end
  end

  context "when something fails before the email is sent" do
    let!(:queued_reply) do
      create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "queued", from_address: "support@example.com")
    end

    before { allow(ITSM::OutboundEmails::ReplyAvailability).to receive(:new).and_raise(ActiveRecord::LockWaitTimeout) }

    it "marks the reply as not sent" do
      expect(result.errors.symbols_for(:base)).to eq([:unexpected_error])
      expect(queued_reply.reload).to have_attributes(status: "failed", error_code: "unexpected_error")
    end
  end

  context "when the SMTP server cannot be reached" do
    let(:retry_later) { false }
    let!(:queued_reply) do
      create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "queued", from_address: "support@example.com")
    end

    subject(:result) { described_class.new.call(journal:, sender_id: sender.id, retry_later:) }

    before { allow(OpenProject::SsrfProtection).to receive(:resolver).and_return(->(_host) { [] }) }

    it "marks the reply as not sent" do
      expect(result.errors.symbols_for(:base)).to eq([:unreachable])
      expect(queued_reply.reload).to have_attributes(status: "failed", error_code: "unreachable")
    end

    it "adds the failure to the activity as the system" do
      expect(delivery_entries).to contain_exactly(
        have_attributes(user: User.system,
                        cause: { "type" => "comment_delivery", "audience" => "email_reply", "journal_id" => journal.id,
                                 "status" => "failed", "error_code" => "unreachable" })
      )
    end

    context "when adding it to the activity fails" do
      before { allow(Journals::CreateService).to receive(:new).and_raise(ActiveRecord::LockWaitTimeout) }

      it "still marks the reply as not sent" do
        expect(result.errors.symbols_for(:base)).to eq([:unreachable])
        expect(queued_reply.reload).to have_attributes(status: "failed", error_code: "unreachable")
      end
    end

    context "when it will be tried again" do
      let(:retry_later) { true }

      it "keeps the reply queued" do
        expect(result.errors.symbols_for(:base)).to eq([:unreachable])
        expect(queued_reply.reload).to have_attributes(status: "queued", error_code: "unreachable")
      end

      it "adds the first retry to the activity" do
        expect(delivery_entries.map(&:cause))
          .to contain_exactly(include("status" => "queued", "error_code" => "unreachable"))
      end

      context "when an earlier try was already retried" do
        let!(:queued_reply) do
          create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "queued", error_code: "unreachable",
                                      from_address: "support@example.com")
        end

        it "adds nothing more to the activity" do
          expect(delivery_entries).to be_empty
        end
      end
    end
  end

  context "when a reply gets through after a problem" do
    let!(:queued_reply) do
      create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "queued", from_address: "support@example.com")
    end
    let!(:problem) do
      Journals::CreateService
        .new(work_package, User.system)
        .call(cause: Journal::CausedByCommentDelivery.new(audience: "email_reply", journal_id: journal.id, status: "failed"))
        .result
    end

    it "adds the delivery to the activity" do
      expect(result).to be_success
      expect(delivery_entries.map(&:cause)).to contain_exactly(
        problem.cause,
        { "type" => "comment_delivery", "audience" => "email_reply", "journal_id" => journal.id, "status" => "sent" }
      )
    end

    it "notifies nobody" do
      expect { result }.not_to change(Notification, :count)
    end
  end

  context "when the project has no outgoing mailbox" do
    let!(:outgoing_mailbox) { nil }

    it "sends nothing" do
      expect(result).to be_failure
      expect(result.errors.symbols_for(:base)).to eq([:not_available])
      expect(ITSM::EmailMessage.replies_to(journal)).to be_empty
    end
  end

  context "when the requester got many confirmations within a day" do
    before do
      create_list(:itsm_email_message, ITSM::OutboundEmails::SendConfirmationService::CONFIRMATIONS_PER_REQUESTER,
                  direction: "outbound", status: "sent", to_addresses: ["requester@customer.example"])
    end

    it "still sends the reply" do
      expect(result).to be_success
    end
  end
end
