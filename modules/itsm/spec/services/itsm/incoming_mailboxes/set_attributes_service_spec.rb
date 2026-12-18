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

RSpec.describe ITSM::IncomingMailboxes::SetAttributesService, type: :model do
  let(:user) { build_stubbed(:user) }
  let(:mailbox) { ITSM::IncomingMailbox.new }
  let(:service) do
    described_class.new(user:, model: mailbox, contract_class: ITSM::IncomingMailboxes::CreateContract)
  end

  describe "#set_default_attributes" do
    it "sets the incoming mailbox active per default" do
      service.call
      expect(mailbox.active).to be true
    end

    it "adds an error as an IMAP mail server is missing" do
      service.call
      expect(mailbox.errors[:mail_server]).to include("must exist")
    end

    context "with an existing IMAP mail server" do
      let(:mail_server) { create(:itsm_mail_server, :imap) }

      before { mail_server }

      it "sets the existing IMAP mail server as the referenced server per default" do
        service.call
        expect(mailbox.mail_server).to eq(mail_server)
      end
    end
  end

  context "if setting a username" do
    it "normalizes the username" do
      service.call(username: "  DarthVader   ")
      expect(mailbox.username).to eq("DarthVader")
    end
  end

  context "if setting an email" do
    it "normalizes the email" do
      service.call(email: "  HELPdesk@Death.Star   ")
      expect(mailbox.email).to eq("helpdesk@death.star")
    end
  end

  context "if setting aliases" do
    it "normalizes the aliases" do
      service.call(aliases: ["helpdesk@death.star", "HelpDesk@Death.Star", nil, " private@palpatine.post  "])
      expect(mailbox.aliases).to eq(%w[helpdesk@death.star private@palpatine.post])
    end
  end
end
