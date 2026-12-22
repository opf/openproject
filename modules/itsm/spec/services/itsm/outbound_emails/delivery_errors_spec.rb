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

RSpec.describe ITSM::OutboundEmails::DeliveryErrors do
  described_class::ALL.each do |code, handling|
    it "has a message and a reason for #{code}" do
      message = ITSM::EmailMessage.new.tap { it.errors.add(:base, code) }

      expect(message.errors.full_messages).to contain_exactly(be_present)
      expect(I18n.t(handling.reason, scope: "itsm.reply_audience.delivery.reasons")).to be_present
    end
  end

  it "treats an unknown code as an unexpected error" do
    expect(described_class.of("lost_in_space")).to eq(described_class.of(:unexpected_error))
  end
end
