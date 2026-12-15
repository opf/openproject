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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe Sprints::CreatedResolved do
  subject(:created_resolved) { described_class.new(sprint:, project:) }

  shared_let(:project) { create(:project) }
  shared_let(:role) { create(:project_role, permissions: %i[view_work_packages view_sprints]) }
  shared_let(:open_status) { create(:status, name: "Open", is_default: true) }
  shared_let(:closed_status) { create(:status, name: "Closed", category: "closed") }
  shared_let(:done_status) { create(:status, name: "Delivered") }

  let(:first_monday) { Date.new(2026, 10, 12) }
  let(:first_tuesday) { Date.new(2026, 10, 13) }
  let(:first_wednesday) { Date.new(2026, 10, 14) }
  let(:second_friday) { Date.new(2026, 10, 23) }

  let(:sprint_start) { at_hour(first_monday, 9) }
  let(:before_sprint) { at_hour(first_monday - 3.days, 12) }
  let(:now) { at_hour(first_wednesday, 12) }

  let(:sprint_status) { :active }
  let(:started_at) { sprint_start }
  let(:finish_date) { second_friday }

  let(:sprint) do
    create(:sprint, sprint_status, project:, start_date: first_monday, finish_date:, started_at:)
  end

  current_user { create(:user, member_with_roles: { project => role }) }

  def at_hour(date, hour)
    date.in_time_zone + hour.hours
  end

  # In the project from +from+ onwards. Anything journalled, such as a status_id, rides along.
  def counted(from, **journal)
    journalled({ from => journal })
  end

  # A work package whose history is spelled out instant by instant, for the cases where what
  # happened later is the point: a status reopened, a move to another project.
  def journalled(journals)
    create(:work_package, project:, status: open_status,
                          journals: journals.transform_values { { subject: "Counted", **it } })
  end

  def values_at(series, instant)
    series.find { it.at == instant }&.value
  end

  before { week_with_saturday_and_sunday_as_weekend }

  around do |example|
    travel_to(now) { example.run }
  end

  describe "#created" do
    it "counts every work package the project gained, whatever its status" do
      counted(at_hour(first_tuesday, 15))
      counted(at_hour(first_tuesday, 15), status_id: closed_status.id)

      expect(created_resolved.created.last.value).to eq 2.0
    end

    # The scope is the project, which is what makes the chart answer whether the team is keeping
    # up with the work arriving rather than only with what was planned into the sprint.
    it "counts a work package that never was in the sprint" do
      counted(at_hour(first_tuesday, 15), sprint_id: sprint.id)
      counted(at_hour(first_tuesday, 15))

      expect(created_resolved.created.last.value).to eq 2.0
    end

    it "stops at the current time rather than the sprint's finish date" do
      counted(sprint_start)

      expect(created_resolved.created.last.at).to eq now
    end

    # Membership is historic: the journals carry the project the work package was in at the time.
    it "picks a work package up from the moment it joined the project" do
      counted(at_hour(first_tuesday, 15))

      expect(values_at(created_resolved.created, sprint_start)).to eq 0.0
      expect(created_resolved.created.last.value).to eq 1.0
    end

    it "starts from zero however much the project already held" do
      counted(before_sprint)
      counted(at_hour(first_tuesday, 15))

      expect(created_resolved.created.first.value).to eq 0.0
      expect(created_resolved.created.last.value).to eq 1.0
    end

    it "falls below zero when the project loses more than it gains" do
      journalled(before_sprint => {},
                 at_hour(first_tuesday, 15) => { project_id: create(:project).id })

      expect(created_resolved.created.last.value).to eq(-1.0)
    end

    context "when the sprint has not started yet" do
      let(:sprint_status) { :in_planning }
      let(:started_at) { nil }
      let(:now) { at_hour(first_monday - 7.days, 12) }

      it { expect(created_resolved.created).to be_empty }
    end
  end

  describe "#resolved" do
    it "counts only what the project considers done" do
      counted(at_hour(first_tuesday, 15))
      counted(at_hour(first_tuesday, 15), status_id: closed_status.id)

      expect(created_resolved.resolved.last.value).to eq 1.0
    end

    # A status the project nominated counts even though it is not closed globally.
    it "counts a status the project configured as done" do
      project.done_statuses << done_status
      counted(at_hour(first_tuesday, 15), status_id: done_status.id)

      expect(created_resolved.resolved.last.value).to eq 1.0
    end

    it "starts from zero however much the project had already closed" do
      counted(before_sprint, status_id: closed_status.id)
      counted(at_hour(first_tuesday, 15), status_id: closed_status.id)

      expect(created_resolved.resolved.first.value).to eq 0.0
      expect(created_resolved.resolved.last.value).to eq 1.0
    end

    it "falls below zero when more is reopened than resolved" do
      journalled(before_sprint => { status_id: closed_status.id },
                 at_hour(first_tuesday, 15) => { status_id: open_status.id })

      expect(created_resolved.resolved.last.value).to eq(-1.0)
    end

    context "when the sprint has not started yet" do
      let(:sprint_status) { :in_planning }
      let(:started_at) { nil }
      let(:now) { at_hour(first_monday - 7.days, 12) }

      it { expect(created_resolved.resolved).to be_empty }
    end
  end

  # The chart matches the two series by index, which only holds while they share their instants.
  it "samples both series at the very same instants" do
    counted(sprint_start)

    expect(created_resolved.created.map(&:at)).to eq created_resolved.resolved.map(&:at)
  end

  describe "#step" do
    it "samples hourly over a sprint short enough to render that way" do
      expect(created_resolved.step).to eq :hour
    end

    context "with a sprint running longer than a month" do
      let(:finish_date) { first_monday + 60.days }

      it { expect(created_resolved.step).to eq :day }
    end
  end

  describe "#too_long_to_chart?" do
    context "with a sprint running longer than a year" do
      let(:finish_date) { first_monday + 1.year + 1.day }

      it "draws nothing rather than a series nobody could read" do
        counted(sprint_start)

        expect(created_resolved).to be_too_long_to_chart
        expect(created_resolved.created).to be_empty
        expect(created_resolved.resolved).to be_empty
      end
    end
  end

  describe "#anything_to_chart?" do
    it "is true when a work package was created within the window" do
      counted(at_hour(first_tuesday, 15))

      expect(created_resolved).to be_anything_to_chart
    end

    it "is true when a work package was only resolved within the window" do
      journalled(before_sprint => {}, at_hour(first_tuesday, 15) => { status_id: closed_status.id })

      expect(created_resolved).to be_anything_to_chart
    end

    it "is false when nothing changed within the window" do
      counted(before_sprint)

      expect(created_resolved).not_to be_anything_to_chart
    end

    context "when the sprint has not started yet" do
      let(:sprint_status) { :in_planning }
      let(:started_at) { nil }
      let(:now) { before_sprint }

      it "is false, as there is nothing measured yet" do
        counted(before_sprint - 1.day)

        expect(created_resolved).not_to be_anything_to_chart
      end
    end
  end

  # A single sprint is too short a stretch for a trend: what the chart is asked for is whether
  # work has been piling up over the last few of them.
  describe "the sprints the window spans" do
    def preceding_sprint(start_date, finish_date = start_date + 11.days)
      create(:sprint, :completed, project:, start_date:, finish_date:, started_at: at_hour(start_date, 9))
    end

    it "opens with the earliest sprint preceding this one" do
      preceding_sprint(first_monday - 14.days)
      preceding_sprint(first_monday - 28.days)
      earliest = preceding_sprint(first_monday - 42.days)

      expect(created_resolved.created.first.at).to eq earliest.started_at
    end

    it "opens with the sprint itself when none came before it" do
      expect(created_resolved.created.first.at).to eq sprint_start
    end

    it "reaches no further back than six of them" do
      7.times { preceding_sprint(first_monday - ((it + 1) * 14.days)) }
      sixth_back = at_hour(first_monday - 84.days, 9)

      expect(created_resolved.created.first.at).to eq sixth_back
    end

    # Counted from before the window opened, so the series still starts at zero and only the
    # work package added inside it moves the count.
    it "counts from the opening of the whole span rather than of this sprint" do
      preceding_sprint(first_monday - 14.days)
      counted(at_hour(first_monday - 30.days, 12))
      counted(at_hour(first_tuesday, 15))

      expect(created_resolved.created.first.value).to eq 0.0
      expect(created_resolved.created.last.value).to eq 1.0
    end

    # The preceding sprints have been running all along, so there is something to show even
    # though this one has not begun.
    context "when the sprint has not started yet" do
      let(:sprint_status) { :in_planning }
      let(:started_at) { nil }
      let(:now) { at_hour(first_monday - 1.day, 12) }

      it "charts what the preceding sprints measured" do
        earliest = preceding_sprint(first_monday - 14.days)
        counted(at_hour(first_monday - 7.days, 12))

        expect(created_resolved.created.first.at).to eq earliest.started_at
        expect(created_resolved.created.last.value).to eq 1.0
      end
    end

    context "when the sprints together run longer than a year" do
      it "drops the ones that do not fit rather than blanking the chart" do
        preceding_sprint(first_monday - 400.days, first_monday - 380.days)
        nearest = preceding_sprint(first_monday - 30.days)

        expect(created_resolved).not_to be_too_long_to_chart
        expect(created_resolved.created.first.at).to eq nearest.started_at
      end
    end
  end

  describe "visibility" do
    let(:other_user) { create(:user) }

    subject(:created_resolved) { described_class.new(sprint:, project:, user: other_user) }

    # The count follows the user it was given rather than whoever happens to be current.
    it "leaves out work the given user may not see" do
      counted(at_hour(first_tuesday, 15))

      expect(created_resolved.created.map(&:value).uniq).to eq [0.0]
    end
  end
end
