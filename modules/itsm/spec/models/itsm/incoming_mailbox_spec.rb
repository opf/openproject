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

RSpec.describe ITSM::IncomingMailbox do
  subject(:mailbox) { build(:itsm_incoming_mailbox, mail_server:, project:, email:, aliases:, username:, password:) }

  let(:mail_server) { create(:itsm_mail_server, :imap) }
  let(:project) { create(:project) }
  let(:email) { "support@example.com" }
  let(:aliases) { [] }
  let(:username) { "support@example.com" }
  let(:password) { "imap-password" }

  it "uses the module table prefix" do
    expect(described_class.table_name).to eq("itsm_incoming_mailboxes")
  end

  it { is_expected.to be_valid }

  it "hides the password when inspected" do
    expect(mailbox.inspect).not_to include("imap-password")
  end

  describe ".receiving_for" do
    let!(:second) { create(:itsm_incoming_mailbox, project:) }
    let!(:first) { create(:itsm_incoming_mailbox, project:, id: second.id - 1) }
    let!(:inactive) { create(:itsm_incoming_mailbox, project:, active: false) }
    let!(:foreign) { create(:itsm_incoming_mailbox) }

    it "lists the project's active mailboxes, oldest first" do
      expect(described_class.receiving_for(project)).to eq([first, second])
    end
  end

  describe "#addresses" do
    let(:aliases) { ["help@example.com"] }

    it "lists the email and the aliases" do
      expect(mailbox.addresses).to eq(%w[support@example.com help@example.com])
    end
  end

  context "with an invalid email" do
    let(:email) { "support@" }

    it { is_expected.not_to be_valid }
  end

  context "when another mailbox uses the same email" do
    let!(:existing) { create(:itsm_incoming_mailbox, email: "support@example.com") }

    it { is_expected.not_to be_valid }
  end

  context "when another mailbox logs in to the same server with the same username" do
    let!(:existing) { create(:itsm_incoming_mailbox, mail_server:, username: "SUPPORT@example.com") }
    let(:email) { "support+demo@example.com" }

    it { is_expected.not_to be_valid }

    it "is rejected by the database as well" do
      expect { mailbox.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  context "when another mailbox uses the same username on a different server" do
    let!(:existing) { create(:itsm_incoming_mailbox, username:) }
    let(:email) { "support+demo@example.com" }

    it { is_expected.to be_valid }
  end

  context "without a project" do
    let(:project) { nil }

    it { is_expected.not_to be_valid }
  end

  context "when its project is deleted" do
    before { mailbox.save! }

    it "is deleted together with the project" do
      project.destroy

      expect(described_class).not_to exist(mailbox.id)
    end
  end

  describe ".due_for_fetch", :freeze_time, with_flag: { helpdesk: true } do
    let!(:never_fetched) { create(:itsm_incoming_mailbox, next_fetch_at: nil) }
    let!(:due) { create(:itsm_incoming_mailbox, next_fetch_at: 1.minute.ago) }
    let!(:not_yet_due) { create(:itsm_incoming_mailbox, next_fetch_at: 1.minute.from_now) }
    let!(:paused) { create(:itsm_incoming_mailbox, active: false, next_fetch_at: nil) }
    let!(:in_archived_project) { create(:itsm_incoming_mailbox, project: create(:project, active: false)) }
    let!(:helpdesk_disabled) { create(:itsm_incoming_mailbox, project: create(:project, disable_modules: :helpdesk)) }

    it "returns the active mailboxes of help desk projects whose next check is due" do
      expect(described_class.due_for_fetch).to contain_exactly(never_fetched, due)
    end
  end
end
