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

RSpec.describe ResourceAllocations::Overbooking do
  let(:user) { create(:user) }
  let(:monday) { Date.new(2026, 1, 5) }
  let(:tuesday) { Date.new(2026, 1, 6) }
  let(:wednesday) { Date.new(2026, 1, 7) }
  let(:friday) { Date.new(2026, 1, 9) }

  subject(:overbooking) { described_class.new(users: [user]) }

  before do
    # Mon-Fri 8h => 2400 minutes of capacity across the work week.
    create(:user_working_hours, user:, valid_from: Date.new(2025, 1, 1))
  end

  it "marks nothing when the allocations fit" do
    create(:resource_allocation, principal: user, allocated_time: 600)
    create(:resource_allocation, principal: user, allocated_time: 600)

    expect(overbooking.dates_by_user_id).to be_empty
    expect(overbooking.allocation_ids).to be_empty
  end

  it "marks the days with overtime and every allocation with time on them" do
    first = create(:resource_allocation, principal: user, allocated_time: 1500)
    second = create(:resource_allocation, principal: user, allocated_time: 1500)

    expect(overbooking.dates_by_user_id).to eq(user.id => (monday..friday).to_a)
    expect(overbooking.allocation_ids).to contain_exactly(first.id, second.id)
  end

  it "marks an allocation that fits on its own when it shares an overbooked day" do
    fitting = create(:resource_allocation, principal: user, allocated_time: 960, start_date: monday, end_date: tuesday)
    exceeding = create(:resource_allocation, principal: user, allocated_time: 960, start_date: monday, end_date: wednesday)
    create(:resource_allocation, principal: user, allocated_time: 480, start_date: friday, end_date: friday)

    expect(overbooking.dates_by_user_id[user.id]).to eq([monday, tuesday, wednesday])
    expect(overbooking.allocation_ids).to contain_exactly(fitting.id, exceeding.id)
    expect(overbooking.dates_of(fitting)).to eq([monday, tuesday])
    expect(overbooking.dates_of(exceeding)).to eq([monday, tuesday, wednesday])
  end

  it "does not mark a global non-working day" do
    create(:non_working_day, date: tuesday)
    create(:resource_allocation, principal: user, allocated_time: 960 + 120, start_date: monday, end_date: wednesday)

    expect(overbooking.dates_by_user_id[user.id]).to eq([monday, wednesday])
  end

  it "marks an allocation whose window has no working day" do
    unplannable = create(:resource_allocation, principal: user, allocated_time: 240,
                                               start_date: friday + 1, end_date: friday + 2)

    expect(overbooking.dates_by_user_id).to be_empty
    expect(overbooking.allocation_ids).to contain_exactly(unplannable.id)
  end

  it "counts allocations across all projects (capacity is user-level)" do
    in_project_a = create(:resource_allocation, principal: user, allocated_time: 1500,
                                                entity: create(:work_package, project: create(:project)))
    in_project_b = create(:resource_allocation, principal: user, allocated_time: 1500,
                                                entity: create(:work_package, project: create(:project)))

    expect(overbooking.allocation_ids).to contain_exactly(in_project_a.id, in_project_b.id)
  end

  it "ignores filter-based allocations that have no principal" do
    create(:resource_allocation, principal: user, allocated_time: 600)
    create(:resource_allocation, :with_user_filter, start_date: monday, end_date: friday, allocated_time: 5000)

    expect(overbooking.allocation_ids).to be_empty
  end

  context "with several users" do
    let(:other_user) { create(:user) }

    subject(:overbooking) { described_class.new(users: [user, other_user]) }

    before do
      create(:user_working_hours, user: other_user, valid_from: Date.new(2025, 1, 1))
    end

    it "keeps each user's overtime days apart" do
      create(:resource_allocation, principal: user, allocated_time: 600, start_date: monday, end_date: monday)
      create(:resource_allocation, principal: other_user, allocated_time: 600, start_date: friday, end_date: friday)

      expect(overbooking.dates_by_user_id).to eq(user.id => [monday], other_user.id => [friday])
    end

    it "does not mark another user's allocation on a day only one of them works overtime" do
      create(:resource_allocation, principal: user, allocated_time: 600, start_date: monday, end_date: monday)
      fitting = create(:resource_allocation, principal: other_user, allocated_time: 240, start_date: monday, end_date: monday)

      expect(overbooking.dates_of(fitting)).to be_empty
    end

    it "loads everything with a fixed number of queries" do
      allocations = [user, other_user].map do |each_user|
        create(:resource_allocation, principal: each_user, allocated_time: 600, start_date: monday, end_date: monday)
      end

      expect do
        overbooking.allocation_ids
        overbooking.dates_by_user_id
        allocations.each { |allocation| overbooking.dates_of(allocation) }
      end.to have_a_query_limit(2)
    end
  end
end
