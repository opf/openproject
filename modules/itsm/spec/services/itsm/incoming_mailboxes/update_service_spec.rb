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

RSpec.describe ITSM::IncomingMailboxes::UpdateService, type: :model do
  let(:user) { build_stubbed(:user) }
  let(:mailbox) { build_stubbed(:itsm_incoming_mailbox) }
  let(:service) do
    described_class.new(user:, model: mailbox)
  end

  describe "#fetch_succeeded", freeze_time: Time.current.change(usec: 0) do
    it "update the fetch timestamps and clears errors" do
      service.fetch_succeeded

      expect(mailbox).to have_attributes(last_fetched_at: Time.current,
                                         next_fetch_at: nil,
                                         consecutive_failures: 0,
                                         last_error: nil)
    end
  end

  describe "#fetch_failed", freeze_time: Time.current.change(usec: 0) do
    let(:mailbox) { build_stubbed(:itsm_incoming_mailbox, consecutive_failures:, last_fetched_at: 1.day.ago) }
    let(:consecutive_failures) { 0 }

    it "records the failure and retries later" do
      service.fetch_failed(:unreachable)

      expect(mailbox).to have_attributes(consecutive_failures: 1,
                                         last_error: "unreachable",
                                         next_fetch_at: 30.minutes.from_now,
                                         last_fetched_at: 1.day.ago)
    end

    context "with many failures in a row" do
      let(:consecutive_failures) { 10 }

      it "retries at most every 6 hours" do
        service.fetch_failed(:unreachable)

        expect(mailbox.next_fetch_at).to eq(6.hours.from_now)
      end
    end
  end
end
