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

RSpec.describe Sprints::Scopes::OrderByDate do
  shared_let(:project) { create(:project) }

  shared_let(:august_sprint) do
    create(:sprint, project:, name: "August sprint",
                    start_date: Date.new(2025, 8, 1), finish_date: Date.new(2025, 8, 31))
  end
  shared_let(:early_september_sprint) do
    create(:sprint, project:, name: "Early September sprint",
                    start_date: Date.new(2025, 9, 1), finish_date: Date.new(2025, 9, 10))
  end
  shared_let(:late_september_sprint) do
    create(:sprint, project:, name: "Late September sprint",
                    start_date: Date.new(2025, 9, 11), finish_date: Date.new(2025, 9, 20))
  end
  shared_let(:no_dates_sprint) do
    create(:sprint, project:, name: "No dates sprint", start_date: nil, finish_date: nil)
  end

  it "orders sprints by start_date, placing those without dates last" do
    expect(Sprint.order_by_date)
      .to eq([august_sprint, early_september_sprint, late_september_sprint, no_dates_sprint])
  end

  it "can be reversed" do
    expect(Sprint.order_by_date.last).to eq(no_dates_sprint)
  end

  describe "sprints compared with each other" do
    let(:day) { Date.new(2025, 10, 1) }

    def at(date, hour) = date.in_time_zone + hour.hours

    it "prefers the actual start over the planned start date" do
      started_late = create(:sprint, :completed, project:, name: "Started late",
                                                 start_date: day, finish_date: day + 30.days,
                                                 started_at: at(day + 19.days, 9))
      started_between = create(:sprint, :completed, project:, name: "Started between",
                                                    start_date: day + 9.days, finish_date: day + 30.days)

      expect(Sprint.order_by_date.where(id: [started_late, started_between])).to eq([started_between, started_late])
    end

    it "orders overlapping sprints by their actual start, even if the earlier one completed later" do
      long_running = create(:sprint, :completed, project:, name: "Long running",
                                                 start_date: day, finish_date: day + 30.days)
      short_in_between = create(:sprint, :completed, project:, name: "Short in between",
                                                     start_date: day + 9.days, finish_date: day + 14.days)

      expect(Sprint.order_by_date.where(id: [short_in_between, long_running])).to eq([long_running, short_in_between])
    end

    it "places sprints with an actual start before those without, even if the latter are planned to start earlier" do
      started_late = create(:sprint, :active, project:, name: "Started late",
                                              start_date: day, finish_date: day + 5.days,
                                              started_at: at(day + 11.days, 12))
      planned_next = create(:sprint, :in_planning, project:, name: "Planned next",
                                                   start_date: day + 11.days, finish_date: day + 18.days)

      expect(Sprint.order_by_date.where(id: [planned_next, started_late])).to eq([started_late, planned_next])
    end

    it "prefers the actual completion over the planned finish date when the starts are equal" do
      completed_early = create(:sprint, :completed, project:, name: "Completed early",
                                                    start_date: day, finish_date: day + 30.days,
                                                    completed_at: at(day + 4.days, 17))
      planned_shorter = create(:sprint, :active, project:, name: "Planned shorter",
                                                 start_date: day, finish_date: day + 9.days)

      expect(Sprint.order_by_date.where(id: [planned_shorter, completed_early])).to eq([completed_early, planned_shorter])
    end

    it "breaks ties in start_date by finish_date ascending" do
      longer = create(:sprint, project:, name: "Longer", start_date: day, finish_date: day + 19.days)
      shorter = create(:sprint, project:, name: "Shorter", start_date: day, finish_date: day + 9.days)

      expect(Sprint.order_by_date.where(id: [longer, shorter])).to eq([shorter, longer])
    end

    it "breaks ties within the same dates by name ascending" do
      sprint_b = create(:sprint, project:, name: "Sprint B", start_date: day, finish_date: day + 9.days)
      sprint_a = create(:sprint, project:, name: "Sprint A", start_date: day, finish_date: day + 9.days)

      expect(Sprint.order_by_date.where(id: [sprint_a, sprint_b])).to eq([sprint_a, sprint_b])
    end

    it "breaks ties within the same dates and name by id ascending" do
      duplicate_a = create(:sprint, project:, name: "Duplicate", start_date: day, finish_date: day + 9.days)
      duplicate_b = create(:sprint, project:, name: "Duplicate", start_date: day, finish_date: day + 9.days)

      expect(Sprint.order_by_date.where(id: [duplicate_b, duplicate_a])).to eq([duplicate_a, duplicate_b])
    end
  end

  describe ".order_by_date_in" do
    let(:day) { Date.new(2025, 10, 1) }
    let(:owner) do
      create(:project, sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                       sprint_management: Projects::SprintSettings::TEAM_MANAGED)
    end
    let(:receiver) { create(:project, parent: owner, sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED) }
    let!(:planned_first) do
      create(:sprint, :in_planning, project: owner, name: "Planned first", start_date: day, finish_date: day + 9.days)
    end
    let!(:planned_second) do
      create(:sprint, :in_planning, project: owner, name: "Planned second",
                                    start_date: day + 10.days, finish_date: day + 19.days)
    end
    let(:sprints) { Sprint.where(id: [planned_first, planned_second]) }

    context "when the sprints are team managed", with_flag: { team_managed_sprints: true } do
      it "places the sprint the project started first" do
        create(:sprint_execution, sprint: planned_second, project: receiver, started_at: day.in_time_zone)

        expect(sprints.order_by_date_in(receiver)).to eq([planned_second, planned_first])
      end

      it "ignores sprints only other projects started" do
        create(:sprint_execution, sprint: planned_second, project: owner, started_at: day.in_time_zone)

        expect(sprints.order_by_date_in(receiver)).to eq([planned_first, planned_second])
      end

      it "orders by the project's actual start" do
        create(:sprint_execution, sprint: planned_first, project: receiver,
                                  started_at: day.in_time_zone + 5.days, completed_at: day.in_time_zone + 6.days)
        create(:sprint_execution, sprint: planned_second, project: receiver, started_at: day.in_time_zone + 2.days)

        expect(sprints.order_by_date_in(receiver)).to eq([planned_second, planned_first])
      end

      it "orders by the project's actual completion when the starts are equal" do
        planned_second.update_columns(start_date: day)
        create(:sprint_execution, sprint: planned_first, project: receiver,
                                  started_at: day.in_time_zone, completed_at: day.in_time_zone + 9.days)
        create(:sprint_execution, sprint: planned_second, project: receiver,
                                  started_at: day.in_time_zone, completed_at: day.in_time_zone + 3.days)

        expect(sprints.order_by_date_in(receiver)).to eq([planned_second, planned_first])
      end

      it "orders centrally managed sprints by their central state" do
        central_owner = create(:project)
        central_planned = create(:sprint, :in_planning, project: central_owner, start_date: day, finish_date: day + 9.days)
        central_started = create(:sprint, :active, project: central_owner, start_date: day + 10.days,
                                                   finish_date: day + 19.days, started_at: day.in_time_zone)

        expect(Sprint.where(id: [central_planned, central_started]).order_by_date_in(central_owner))
          .to eq([central_started, central_planned])
      end
    end

    context "when the team_managed_sprints flag is inactive" do
      it "orders by the central state" do
        create(:sprint_execution, sprint: planned_second, project: receiver, started_at: day.in_time_zone)

        expect(sprints.order_by_date_in(receiver)).to eq([planned_first, planned_second])
      end
    end
  end
end
