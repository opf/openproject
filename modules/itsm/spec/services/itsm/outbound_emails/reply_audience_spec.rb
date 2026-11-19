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

  subject(:audience) { described_class.new }

  it "is registered as a comment audience" do
    expect(WorkPackages::CommentAudiences.find("email_reply")).to be_a(described_class)
  end

  it "describes itself for the comment editor and the activity" do
    expect(audience).to have_attributes(
      key: "email_reply",
      label: "Reply to recipients",
      description: "Add a regular comment that will also trigger an email to the requester and recipients of this work package.",
      icon: :"op-mail-sent",
      internal?: false,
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
    let(:availability) { instance_double(ITSM::OutboundEmails::ReplyAvailability, available?: available) }
    let(:available) { true }

    before do
      allow(ITSM::OutboundEmails::ReplyAvailability)
        .to receive(:new).with(work_package:, user: journal.user).and_return(availability)
    end

    it "queues the comment to be sent as a reply" do
      audience.deliver(journal)

      expect(ITSM::OutboundEmails::SendReplyJob).to have_been_enqueued.with(journal)
    end

    context "when replying is not available for the work package and the author" do
      let(:available) { false }

      it "queues nothing" do
        audience.deliver(journal)

        expect(ITSM::OutboundEmails::SendReplyJob).not_to have_been_enqueued
      end
    end
  end

  describe "#delivered?", with_flag: { helpdesk: true }, with_settings: { helpdesk_enabled: true } do
    subject { audience.delivered?(journal) }

    it { is_expected.to be(false) }

    context "with a sent email for the comment" do
      before { create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "sent") }

      it { is_expected.to be(true) }

      context "when the help desk is turned off in the administration", with_settings: { helpdesk_enabled: false } do
        it { is_expected.to be(false) }

        it "looks nothing up" do
          expect { audience.delivered?(journal) }.to have_a_query_limit(0)
        end
      end
    end

    context "with an email for the comment that was not sent yet" do
      before { create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "queued") }

      it { is_expected.to be(false) }
    end

    context "with an email for the comment that could not be sent" do
      before { create(:itsm_email_message, thread:, journal:, direction: "outbound", status: "failed") }

      it { is_expected.to be(false) }
    end

    context "with an inbound email for the comment" do
      before { create(:itsm_email_message, thread:, journal:) }

      it { is_expected.to be(false) }
    end

    context "with an outbound email for another comment of the work package" do
      let(:other_journal) { work_package.journals.first }

      before { create(:itsm_email_message, thread:, journal: other_journal, direction: "outbound", status: "sent") }

      it { is_expected.to be(false) }

      it "looks up the sent comments of the work package once per request" do
        journals = [journal, other_journal]

        expect { journals.each { audience.delivered?(it) } }.to have_a_query_limit(1)
      end
    end
  end
end
