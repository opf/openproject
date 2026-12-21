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
      expect(ITSM::OutboundEmails::SendReplyJob).to have_been_enqueued.with(journal)
    end

    context "when the reply could not be stored" do
      let(:queued) { false }

      it "sends nothing" do
        audience.deliver(journal)

        expect(ITSM::OutboundEmails::SendReplyJob).not_to have_been_enqueued
      end
    end
  end
end
