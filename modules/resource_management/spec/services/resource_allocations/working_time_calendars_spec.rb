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

RSpec.describe ResourceAllocations::WorkingTimeCalendars do
  let(:user) { create(:user) }
  let(:other_user) { create(:user) }
  let!(:unscheduled_user) { create(:user) }
  let(:monday) { Date.new(2026, 1, 5) }
  let(:friday) { Date.new(2026, 1, 9) }
  let(:users) { [user, other_user, unscheduled_user] }

  subject(:calendars) { described_class.new(users:, range: monday..friday) }

  before do
    create(:user_working_hours, user:, valid_from: Date.new(2025, 1, 1))
    create(:user_working_hours, user: other_user, valid_from: Date.new(2025, 1, 1))
    create(:user_non_working_time, user:, start_date: monday, end_date: monday)
    create(:non_working_day, date: friday)
  end

  it "returns a calendar per user with that user's own non-working time and the global holidays" do
    expect(calendars.for(user).each_day.to_h.values_at(monday, friday)).to eq([0, 0])
    expect(calendars.for(other_user).each_day.to_h.values_at(monday, friday)).to eq([480, 0])
  end

  it "returns nothing for a user without a working schedule" do
    expect(calendars.for(unscheduled_user)).to be_nil
  end

  it "loads the calendars of all users with a fixed number of queries" do
    expect { users.each { |each_user| calendars.for(each_user)&.total } }.to have_a_query_limit(3)
  end
end
