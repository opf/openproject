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

RSpec.describe Sprints::Scopes::OrderByActivity do
  shared_let(:project) { create(:project) }

  shared_let(:active_sprint) do
    create(:sprint, :active, project:,
                             name: "Active sprint",
                             start_date: Date.new(2025, 9, 1),
                             finish_date: Date.new(2025, 9, 10))
  end
  shared_let(:in_planning_sprint_later) do
    create(:sprint, :in_planning, project:,
                                  name: "Later planning sprint",
                                  start_date: Date.new(2025, 9, 11),
                                  finish_date: Date.new(2025, 9, 20))
  end
  shared_let(:in_planning_sprint_earlier) do
    create(:sprint, :in_planning, project:,
                                  name: "Earlier planning sprint",
                                  start_date: Date.new(2025, 9, 1),
                                  finish_date: Date.new(2025, 9, 10))
  end
  shared_let(:in_planning_sprint_no_dates) do
    create(:sprint, :in_planning, project:,
                                  name: "No dates planning sprint",
                                  start_date: nil,
                                  finish_date: nil)
  end
  shared_let(:completed_sprint_b) do
    create(:sprint, :completed, project:,
                                name: "Completed sprint B",
                                start_date: Date.new(2025, 8, 1),
                                finish_date: Date.new(2025, 8, 31))
  end
  shared_let(:completed_sprint_a) do
    create(:sprint, :completed, project:,
                                name: "Completed sprint A",
                                start_date: Date.new(2025, 8, 1),
                                finish_date: Date.new(2025, 8, 31))
  end

  it "orders active first, then in_planning, then completed" do
    expected_order = [
      active_sprint,
      in_planning_sprint_earlier,
      in_planning_sprint_later,
      in_planning_sprint_no_dates,
      completed_sprint_a,
      completed_sprint_b
    ]

    expect(Sprint.order_by_activity).to eq(expected_order)
  end

  it "orders sprints with the same status by start_date ascending" do
    expected_order = [
      in_planning_sprint_earlier,
      in_planning_sprint_later,
      in_planning_sprint_no_dates
    ]

    expect(Sprint.order_by_activity.in_planning).to eq(expected_order)
  end

  it "orders completed sprints by their actual start over the planned start date" do
    started_late = create(:sprint, :completed, project:, name: "Started late",
                                               start_date: Date.new(2025, 10, 1), finish_date: Date.new(2025, 10, 31),
                                               started_at: Time.zone.local(2025, 10, 20, 9))
    started_between = create(:sprint, :completed, project:, name: "Started between",
                                                  start_date: Date.new(2025, 10, 10), finish_date: Date.new(2025, 10, 31))

    expect(Sprint.order_by_activity.where(id: [started_late, started_between])).to eq([started_between, started_late])
  end

  it "places sprints without dates last within their status group" do
    expect(Sprint.order_by_activity.in_planning.last).to eq(in_planning_sprint_no_dates)
  end

  it "breaks ties within the same status and dates by name ascending" do
    expect(Sprint.order_by_activity.completed).to eq([completed_sprint_a, completed_sprint_b])
  end

  it "breaks ties by name with numbers naturally" do
    sprint10 = create(:sprint, :completed, project:,
                                           name: "Sprint 10",
                                           start_date: Date.new(2025, 8, 1),
                                           finish_date: Date.new(2025, 8, 31))
    sprint2 = create(:sprint, :completed, project:,
                                          name: "Sprint 2",
                                          start_date: Date.new(2025, 8, 1),
                                          finish_date: Date.new(2025, 8, 31))

    expect(Sprint.order_by_activity.completed.where(id: [sprint10, sprint2])).to eq([sprint2, sprint10])
  end

  it "breaks ties within the same status, dates, and name by id ascending" do
    duplicate_a = create(:sprint, :completed, project:,
                                              name: "Duplicate",
                                              start_date: Date.new(2025, 8, 1),
                                              finish_date: Date.new(2025, 8, 31))
    duplicate_b = create(:sprint, :completed, project:,
                                              name: "Duplicate",
                                              start_date: Date.new(2025, 8, 1),
                                              finish_date: Date.new(2025, 8, 31))

    expect(Sprint.order_by_activity).to include(duplicate_a, duplicate_b)
    idx_a = Sprint.order_by_activity.to_a.index(duplicate_a)
    idx_b = Sprint.order_by_activity.to_a.index(duplicate_b)
    expect(idx_a).to be < idx_b
  end

  describe ".order_by_activity_in", with_flag: { team_managed_sprints: true } do
    let(:owner) do
      create(:project, sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                       sprint_management: Projects::SprintSettings::TEAM_MANAGED)
    end
    let(:receiver) { create(:project, parent: owner, sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED) }
    let!(:completed_in_receiver) do
      create(:sprint, :in_planning, project: owner, name: "Completed in receiver",
                                    start_date: Date.new(2025, 8, 1), finish_date: Date.new(2025, 8, 31))
    end
    let!(:active_in_owner_only) do
      create(:sprint, :in_planning, project: owner, name: "Active in owner only",
                                    start_date: Date.new(2025, 9, 1), finish_date: Date.new(2025, 9, 10))
    end
    let!(:active_in_receiver) do
      create(:sprint, :in_planning, project: owner, name: "Active in receiver",
                                    start_date: Date.new(2025, 9, 11), finish_date: Date.new(2025, 9, 20))
    end

    before do
      create(:sprint_execution, :completed, sprint: completed_in_receiver, project: receiver)
      create(:sprint_execution, sprint: active_in_owner_only, project: owner)
      create(:sprint_execution, sprint: active_in_receiver, project: receiver)
    end

    it "orders by the project's status: active first, then in planning, then completed" do
      expect(Sprint.where(project: owner).order_by_activity_in(receiver))
        .to eq([active_in_receiver, active_in_owner_only, completed_in_receiver])
    end

    it "orders centrally managed sprints by their central status" do
      expect(Sprint.where(project:).order_by_activity_in(project)).to eq(Sprint.where(project:).order_by_activity.to_a)
    end
  end
end
