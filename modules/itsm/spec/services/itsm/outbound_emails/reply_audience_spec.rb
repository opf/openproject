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

RSpec.describe ITSM::OutboundEmails::ReplyAudience do
  let(:work_package) { create(:work_package) }
  let(:user) { build_stubbed(:user) }
  let(:journal) { create(:work_package_journal, journable: work_package, notes: "We fixed it.", version: 2) }
  let(:thread) { create(:itsm_email_thread, work_package:) }

  subject(:audience) { described_class.new }

  it "is registered as a comment audience" do
    expect(WorkPackages::CommentAudiences.find("email_reply")).to be_a(described_class)
  end

  it "describes itself for the comment editor and the activity" do
    expect(audience).to have_attributes(
      key: "email_reply",
      label: "Reply to recipients",
      description: a_string_ending_with("recipients of this work package. It can't be edited once posted."),
      icon: :"op-mail-sent",
      internal?: false,
      editable?: false,
      highlight: :external,
      confirmation: have_attributes(
        title: "Email this comment to the recipients?",
        description: a_string_including("emailed to the requester and the recipients"),
        button_text: "Reply to recipients"
      )
    )
  end

  describe "#available?" do
    let(:availability) { instance_double(ITSM::OutboundEmails::ReplyAvailability, available?: true) }

    before do
      allow(ITSM::OutboundEmails::ReplyAvailability).to receive(:new).with(work_package:, user:).and_return(availability)
    end

    it "asks the reply availability" do
      expect(audience.available?(work_package:, user:)).to be(true)
    end
  end

  describe "#deliver" do
    let(:service) { instance_double(ITSM::OutboundEmails::QueueReplyService, call: ServiceResult.new(success: queued)) }
    let(:queued) { true }

    before { allow(ITSM::OutboundEmails::QueueReplyService).to receive(:new).and_return(service) }

    it "stores the reply as queued and sends it in the background" do
      audience.deliver(journal)

      expect(service).to have_received(:call).with(journal:)
      expect(ITSM::OutboundEmails::SendReplyJob).to have_been_enqueued.with(journal, journal.user_id)
    end

    context "when the job can't be enqueued", with_flag: { helpdesk: true }, with_settings: { helpdesk_enabled: true } do
      before do
        allow(ITSM::OutboundEmails::QueueReplyService).to receive(:new).and_call_original
        allow(ITSM::OutboundEmails::SendReplyJob).to receive(:perform_later).and_raise(ActiveJob::EnqueueError)
        create(:itsm_outgoing_mailbox, project: work_package.project)
        thread
      end

      it "doesn't leave the reply queued, so it can be sent again" do
        expect { ActiveRecord::Base.transaction(requires_new: true) { audience.deliver(journal) } }
          .to raise_error(ActiveJob::EnqueueError)
        expect(ITSM::EmailMessage.replies_to(journal)).to be_empty
      end
    end

    context "when the reply could not be stored" do
      let(:queued) { false }

      it "sends nothing" do
        audience.deliver(journal)

        expect(ITSM::OutboundEmails::SendReplyJob).not_to have_been_enqueued
      end
    end
  end

  describe "#redeliverable?", with_flag: { helpdesk: true }, with_settings: { helpdesk_enabled: true } do
    subject { audience.redeliverable?(journal, user:) }

    let(:status) { "failed" }
    let(:error_code) { "delivery_failed" }
    let(:availability) { instance_double(ITSM::OutboundEmails::ReplyAvailability, available?: true) }

    before do
      create(:itsm_email_message, thread:, journal:, direction: "outbound", status:, error_code:) if status
      allow(ITSM::OutboundEmails::ReplyAvailability).to receive(:new).with(work_package:, user:).and_return(availability)
    end

    it { is_expected.to be(true) }

    context "when replying wasn't possible then, but is now" do
      let(:error_code) { "not_available" }

      it { is_expected.to be(true) }
    end

    context "when the email was never queued" do
      let(:status) { nil }
      let(:error_code) { nil }

      it { is_expected.to be(true) }
    end

    context "when the email is still being sent or retried" do
      let(:status) { "queued" }

      it { is_expected.to be(false) }
    end

    context "when the email was sent" do
      let(:status) { "sent" }

      it { is_expected.to be(false) }
    end

    context "when the user can't reply" do
      let(:availability) { instance_double(ITSM::OutboundEmails::ReplyAvailability, available?: false) }

      it { is_expected.to be(false) }
    end

    %w[recipient_rejected message_too_large].each do |code|
      context "when it failed with #{code}, which sending the same email again can't fix" do
        let(:error_code) { code }

        it { is_expected.to be(false) }
      end
    end
  end

  describe "#redeliver", with_flag: { helpdesk: true }, with_settings: { helpdesk_enabled: true } do
    let!(:failed_reply) do
      create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "failed", error_code: "delivery_failed")
    end

    before { create(:itsm_outgoing_mailbox, project: work_package.project, sender_email: "support@example.com") }

    it "queues the same email again and sends it in the background" do
      expect(audience.delivery(journal)).to have_attributes(state: :failed)

      expect(audience.redeliver(journal, user:)).to be_success

      expect(failed_reply.reload).to have_attributes(status: "queued", error_code: nil)
      expect(ITSM::OutboundEmails::SendReplyJob).to have_been_enqueued.with(journal, user.id)
      expect(audience.delivery(journal)).to have_attributes(state: :pending)
    end

    context "when another request already sent it again" do
      before { failed_reply.update!(status: "queued") }

      it "does nothing" do
        expect(audience.redeliver(journal, user:)).to be_failure
        expect(ITSM::OutboundEmails::SendReplyJob).not_to have_been_enqueued
      end
    end

    context "when the email was never queued" do
      let!(:failed_reply) { nil }

      before { thread }

      it "queues it and sends it in the background" do
        expect(audience.redeliver(journal, user:)).to be_success

        expect(ITSM::EmailMessage.replies_to(journal)).to contain_exactly(have_attributes(status: "queued"))
        expect(ITSM::OutboundEmails::SendReplyJob).to have_been_enqueued.with(journal, user.id)
      end
    end
  end

  describe "#recorded_delivery" do
    it "reads a recorded failure with its reason" do
      cause = Journal::CausedByCommentDelivery.new(audience: "email_reply", journal_id: 1,
                                                   status: "failed", error_code: "recipient_rejected")

      expect(audience.recorded_delivery(cause.to_hash))
        .to have_attributes(state: :failed,
                            label: "Could not be sent to the recipients by email",
                            reason: "The mail server rejected a recipient's address.")
    end

    it "reads a recorded retry" do
      cause = Journal::CausedByCommentDelivery.new(audience: "email_reply", journal_id: 1,
                                                   status: "queued", error_code: "unreachable")

      expect(audience.recorded_delivery(cause.to_hash))
        .to have_attributes(state: :pending, reason: "The mail server can't be reached or is busy. Trying again.")
    end
  end

  describe "#comment_details", type: :component, with_flag: { helpdesk: true }, with_settings: { helpdesk_enabled: true } do
    subject(:details) { audience.comment_details(journal, user:) }

    let(:thread) { create(:itsm_email_thread, work_package:, requester_name: "Max Mustermann") }
    let(:permissions) { %i[view_work_packages add_work_package_comments] }
    let(:user) { create(:user, member_with_permissions: { work_package.project => permissions }) }

    it "shows nothing when the email was never queued" do
      expect(details).to be_nil
    end

    context "with an email for the comment" do
      before do
        create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "sent",
                                    to_addresses: ["requester@customer.example"],
                                    cc_addresses: ["colleague@customer.example"])
      end

      it "shows who it went to" do
        render_inline(details)

        expect(page).to have_test_selector("op-itsm-recipients-requester",
                                           text: "Max Mustermann (requester@customer.example)")
        expect(page).to have_test_selector("op-itsm-recipients-cc", text: "colleague@customer.example")
      end

      it "looks up the replies of the work package once per request" do
        other = create(:work_package_journal, journable: work_package, notes: "Another one", version: 3)

        audience.comment_details(journal, user:)

        expect { audience.comment_details(other, user:) }.to have_a_query_limit(0)
      end

      context "when the user may not comment" do
        let(:permissions) { %i[view_work_packages] }

        it "keeps the addresses to those who can reply" do
          expect(details).to be_nil
        end
      end
    end

    context "when the help desk is turned off", with_settings: { helpdesk_enabled: false } do
      before { create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "sent") }

      it { is_expected.to be_nil }
    end
  end

  describe "#composer_details", type: :component do
    subject(:details) { audience.composer_details(work_package:) }

    it "shows nothing without an email thread" do
      expect(details).to be_nil
    end

    context "with an email thread" do
      before do
        create(:itsm_email_thread, work_package:, requester_name: "Max Mustermann", recipients: ["colleague@customer.example"])
      end

      it "shows who the reply will go to" do
        render_inline(details)

        expect(page).to have_test_selector("op-itsm-recipients-requester",
                                           text: "Max Mustermann (requester@customer.example)")
        expect(page).to have_test_selector("op-itsm-recipients-cc", text: "colleague@customer.example")
      end
    end
  end

  describe "#delivery", with_flag: { helpdesk: true }, with_settings: { helpdesk_enabled: true } do
    subject(:delivery) { audience.delivery(journal) }

    it "failed when the email was never queued" do
      thread

      expect(delivery).to have_attributes(state: :failed, reason: "An unexpected error occurred. Ask an administrator.")
    end

    context "when the email thread was erased" do
      before do
        create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "sent")
        thread.destroy!
      end

      it "shows nothing" do
        expect(delivery).to be_nil
      end
    end

    context "with a sent email for the comment" do
      before { create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "sent") }

      it "is delivered" do
        expect(delivery).to have_attributes(state: :delivered,
                                            label: "Sent to the recipients by email",
                                            icon: :"op-mail-sent")
      end

      context "when the help desk is turned off in the administration", with_settings: { helpdesk_enabled: false } do
        it { is_expected.to be_nil }

        it "looks nothing up" do
          expect { audience.delivery(journal) }.to have_a_query_limit(0)
        end
      end
    end

    context "with an email for the comment that was not sent yet" do
      let(:error_code) { nil }

      before { create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "queued", error_code:) }

      it "is pending" do
        expect(delivery).to have_attributes(state: :pending,
                                            label: "Sending to the recipients by email",
                                            icon: :clock,
                                            reason: nil)
      end

      context "when the last attempt failed" do
        let(:error_code) { "unreachable" }

        it "is pending and says it's trying again" do
          expect(delivery).to have_attributes(state: :pending,
                                              reason: "The mail server can't be reached or is busy. Trying again.")
        end
      end
    end

    context "with an email for the comment that could not be sent" do
      let(:error_code) { "not_available" }

      before { create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "failed", error_code:) }

      it "is failed with the reason" do
        expect(delivery).to have_attributes(state: :failed,
                                            label: "Could not be sent to the recipients by email",
                                            icon: :alert,
                                            reason: "Replying is no longer possible for this work package.")
      end

      context "when the mail server rejected a recipient" do
        let(:error_code) { "recipient_rejected" }

        it "says so" do
          expect(delivery.reason).to eq("The mail server rejected a recipient's address.")
        end
      end

      context "when the outgoing mailbox failed" do
        let(:error_code) { "delivery_failed" }

        it "asks for an administrator" do
          expect(delivery.reason).to start_with("The outgoing mailbox isn't working.")
        end
      end
    end

    context "with an inbound email for the comment" do
      before { create(:itsm_email_message, thread:, journal:) }

      it { is_expected.to have_attributes(state: :failed) }
    end

    context "with an outbound email for another comment of the work package" do
      let(:other_journal) { work_package.journals.first }

      before { create(:itsm_email_message, thread:, journal: other_journal, direction: "outbound", status: "sent") }

      it { is_expected.to have_attributes(state: :failed) }

      it "looks up the replies and the thread of the work package once per request" do
        journals = [journal, other_journal, create(:work_package_journal, journable: work_package, notes: "More", version: 3)]

        expect { journals.each { audience.delivery(it) } }.to have_a_query_limit(2)
      end
    end
  end

  describe "#delivery_changed_journal_ids", with_flag: { helpdesk: true }, with_settings: { helpdesk_enabled: true } do
    subject { audience.delivery_changed_journal_ids(work_package:, since: 1.minute.ago) }

    let(:other_journal) { work_package.journals.first }

    before do
      create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "sent")
      create(:itsm_email_message, thread:, journal: other_journal, direction: "outbound", status: "failed",
                                  updated_at: 1.hour.ago)
      create(:itsm_email_message, thread:, direction: "outbound", status: "sent")
    end

    it "returns the comments whose reply changed since then" do
      expect(subject).to contain_exactly(journal.id)
    end

    context "when the help desk is turned off in the administration", with_settings: { helpdesk_enabled: false } do
      it { is_expected.to be_empty }
    end
  end
end
