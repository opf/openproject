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

RSpec.describe ResourceAllocations::Utilization do
  let(:user) { create(:user) }
  let(:other_user) { create(:user) }
  let(:monday) { Date.new(2026, 1, 5) }
  let(:friday) { Date.new(2026, 1, 9) }
  let(:range) { monday..friday }

  subject(:utilization) { described_class.new(users: [user, other_user], range:) }

  before do
    # Mon-Fri 8h => 2400 minutes of capacity across the work week.
    create(:user_working_hours, user:, valid_from: Date.new(2025, 1, 1))
    create(:user_working_hours, user: other_user, valid_from: Date.new(2025, 1, 1), monday: 0)
  end

  it "returns each user's capacity and scheduled minutes within the range" do
    create(:resource_allocation, principal: user, allocated_time: 1200)
    create(:resource_allocation, principal: other_user, allocated_time: 960)

    expect(utilization.scheduled_minutes(user)).to eq(1200)
    expect(utilization.capacity_minutes(user)).to eq(2400)
    expect(utilization.scheduled_minutes(other_user)).to eq(960)
    expect(utilization.capacity_minutes(other_user)).to eq(1920)
  end

  describe "the scheduled minutes" do
    it "counts the time the schedule places within the range" do
      create(:resource_allocation, principal: user, allocated_time: 2000, start_date: monday, end_date: friday)

      expect(described_class.new(users: [user], range: monday..(monday + 1)).scheduled_minutes(user)).to eq(960)
      expect(described_class.new(users: [user], range: friday..friday).scheduled_minutes(user)).to eq(80)
    end

    it "follows the schedule instead of spreading an allocation evenly over its period" do
      create(:resource_allocation, principal: user, allocated_time: 2400, start_date: monday, end_date: friday + 7)

      expect(described_class.new(users: [user], range: monday..friday).scheduled_minutes(user)).to eq(2400)
      expect(described_class.new(users: [user], range: (monday + 7)..(friday + 7)).scheduled_minutes(user)).to eq(0)
    end

    it "includes the overtime placed within the range" do
      create(:resource_allocation, principal: user, allocated_time: 600, start_date: monday, end_date: monday)

      expect(described_class.new(users: [user], range: monday..monday).scheduled_minutes(user)).to eq(600)
    end
  end

  context "with a user working fewer hours on Mondays" do
    let(:part_timer) { create(:user) }
    let(:next_monday) { monday + 7 }

    before do
      create(:user_working_hours, user: part_timer, valid_from: Date.new(2025, 1, 1), monday: 240)
      create(:resource_allocation, principal: part_timer, allocated_time: 720, start_date: friday, end_date: next_monday)
    end

    it "measures each day against the user's working hours on that day" do
      on_friday = described_class.new(users: [part_timer], range: friday..friday)
      on_next_monday = described_class.new(users: [part_timer], range: next_monday..next_monday)

      expect(on_friday.scheduled_minutes(part_timer)).to eq(480)
      expect(on_friday.capacity_minutes(part_timer)).to eq(480)
      expect(on_next_monday.scheduled_minutes(part_timer)).to eq(240)
      expect(on_next_monday.capacity_minutes(part_timer)).to eq(240)
    end
  end

  it "has zero capacity on a weekend" do
    weekend = (friday + 1)..(friday + 2)

    expect(described_class.new(users: [user], range: weekend).capacity_minutes(user)).to eq(0)
  end

  it "ignores minutes scheduled outside the range" do
    create(:resource_allocation, principal: user, allocated_time: 480,
                                 start_date: monday + 7, end_date: friday + 7)

    expect(utilization.scheduled_minutes(user)).to eq(0)
  end

  it "reduces the capacity by global non-working days" do
    create(:non_working_day, date: monday)

    expect(utilization.capacity_minutes(user)).to eq(1920)
  end

  it "reduces the capacity by the user's own non-working time only" do
    create(:user_non_working_time, user:, start_date: monday, end_date: monday + 1)

    expect(utilization.capacity_minutes(user)).to eq(1440)
    expect(utilization.capacity_minutes(other_user)).to eq(1920)
  end

  context "when the user has no working time in the range" do
    before do
      create(:user_non_working_time, user:, start_date: monday, end_date: friday)
    end

    it "has zero capacity" do
      expect(utilization.capacity_minutes(user)).to eq(0)
    end
  end

  context "with a user without a working schedule" do
    let(:unscheduled_user) { create(:user) }

    subject(:utilization) { described_class.new(users: [user, unscheduled_user], range:) }

    it "has no capacity" do
      expect(utilization.capacity_minutes(unscheduled_user)).to be_nil
    end
  end

  it "loads the values for all users with a fixed number of queries" do
    users = [user, other_user, *create_list(:user, 3)]
    users.each { |each_user| create(:resource_allocation, principal: each_user, allocated_time: 600) }
    batch = described_class.new(users:, range:)

    expect do
      users.each do |each_user|
        batch.scheduled_minutes(each_user)
        batch.capacity_minutes(each_user)
      end
    end.to have_a_query_limit(4)
  end
end
