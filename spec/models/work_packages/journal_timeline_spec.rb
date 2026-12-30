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

RSpec.describe WorkPackages::JournalTimeline do
  subject(:relation) { described_class.new(journals, ticks:, user:).relation }

  shared_let(:sunday) { Time.utc(2026, 10, 11, 12) }
  shared_let(:monday) { Time.utc(2026, 10, 12, 12) }
  shared_let(:tuesday) { Time.utc(2026, 10, 13, 12) }
  shared_let(:wednesday) { Time.utc(2026, 10, 14, 12) }

  let(:ticks) { [monday, tuesday, wednesday] }
  let(:journals) { Journal::WorkPackageJournal.all }
  let(:user) { create(:admin) }

  describe "sampling values over time" do
    shared_let(:project) { create(:project) }
    shared_let(:work_package) do
      create(:work_package,
             project:,
             journals: {
               sunday => { story_points: 5 },
               tuesday - 1.hour => { story_points: 8 }
             })
    end

    it "reports the value in effect at each tick" do
      expect(relation.group(:tick).sum(:story_points))
        .to eq(monday => 5, tuesday => 8, wednesday => 8)
    end

    it "yields one row per tick and work package" do
      expect(relation.count).to eq 3
      expect(relation.distinct.count(:work_package_id)).to eq 1
    end

    it "exposes the work package it belongs to" do
      expect(relation.distinct.pluck(:work_package_id)).to eq [work_package.id]
    end

    it "returns read-only entries carrying no work package behavior" do
      entry = relation.order(:tick).last

      expect(entry).to be_a WorkPackages::JournalTimeline::Entry
      expect(entry).to be_readonly
      expect(entry.tick).to eq wednesday
      expect(entry.story_points).to eq 8
      expect(entry.work_package_id).to eq work_package.id
      expect(entry).not_to respond_to :journals
    end

    it "refuses to write through an entry" do
      expect { relation.first.update(story_points: 1) }
        .to raise_error ActiveRecord::ReadOnlyRecord
    end

    describe "querying Entry directly" do
      it "raises rather than reading the journal table unfiltered" do
        expect { WorkPackages::JournalTimeline::Entry.all.to_a }
          .to raise_error WorkPackages::JournalTimeline::Entry::UsedAsDirectQueryError
        expect { WorkPackages::JournalTimeline::Entry.where(story_points: 8).to_a }
          .to raise_error WorkPackages::JournalTimeline::Entry::UsedAsDirectQueryError
      end
    end

    context "when a tick falls exactly on the instant a journal becomes valid" do
      let(:ticks) { [tuesday - 1.hour] }

      it "takes the newly valid journal, since validity_period is lower-bound inclusive" do
        expect(relation.pluck(:story_points)).to eq [8]
      end

      it "takes only that one, excluding the journal whose validity ends there" do
        expect(relation.count).to eq 1
      end
    end

    context "with a second work package" do
      shared_let(:second_work_package) do
        create(:work_package, project:, journals: { sunday => { story_points: 2 } })
      end

      it "sums both at each tick" do
        expect(relation.group(:tick).sum(:story_points))
          .to eq(monday => 7, tuesday => 10, wednesday => 10)
      end

      it "yields a row per work package per tick" do
        expect(relation.count).to eq 6
        expect(relation.distinct.count(:work_package_id)).to eq 2
      end
    end

    context "with a work package unchanged since long before the interval" do
      shared_let(:stale_work_package) do
        create(:work_package, project:, journals: { sunday - 90.days => { story_points: 4 } })
      end

      it "counts it at every tick, since its only journal is still the valid one" do
        expect(relation.group(:tick).sum(:story_points))
          .to eq(monday => 9, tuesday => 12, wednesday => 12)
      end
    end

    context "with a tick from before the work package existed" do
      let(:ticks) { [sunday - 5.days] }

      it { is_expected.to be_empty }
    end

    context "without any ticks" do
      let(:ticks) { [] }

      it { is_expected.to be_empty }
    end
  end

  describe "#series" do
    shared_let(:project) { create(:project) }
    shared_let(:other_project) { create(:project) }
    shared_let(:open) { create(:status) }
    shared_let(:closed) { create(:closed_status) }

    let(:journals) { Journal::WorkPackageJournal.where(project_id: project.id) }
    let(:timeline) { described_class.new(journals, ticks:, user:) }

    def at_ticks(*values) = ticks.zip(values).to_h

    it "counts the work packages in effect at each tick, from the moment they joined" do
      create(:work_package, project:, journals: { tuesday - 1.hour => {} })

      expect(timeline.series(count: {})).to eq(count: at_ticks(0, 1, 1))
    end

    it "stops counting one when its journal ends" do
      create(:work_package, project:, journals: { sunday => {}, tuesday - 1.hour => { project_id: other_project.id } })

      expect(timeline.series(count: {})).to eq(count: at_ticks(1, 0, 0))
    end

    it "counts a work package once per tick however often it was edited in between" do
      create(:work_package, project:, journals: { sunday => { subject: "A" },
                                                  monday + 1.hour => { subject: "B" },
                                                  monday + 2.hours => { subject: "C" } })

      expect(timeline.series(count: {})).to eq(count: at_ticks(1, 1, 1))
    end

    it "counts only the journals matching a condition" do
      create(:work_package, project:, journals: { sunday => { status_id: open.id },
                                                  tuesday - 1.hour => { status_id: closed.id },
                                                  wednesday - 1.hour => { status_id: open.id } })

      expect(timeline.series(all: {}, closed: { status_id: closed.id }))
        .to eq(all: at_ticks(1, 1, 1), closed: at_ticks(0, 1, 0))
    end

    it "sums the value of a column in effect at each tick" do
      create(:work_package, project:, journals: { sunday => { story_points: 5 },
                                                  tuesday - 1.hour => { story_points: 8 },
                                                  wednesday - 1.hour => { story_points: 5 } })

      expect(timeline.series(points: :story_points)).to eq(points: at_ticks(5, 8, 5))
    end

    it "counts a journal at the tick it becomes valid on, and not at the one it ends on" do
      create(:work_package, project:, journals: { monday => { story_points: 5 }, tuesday => { story_points: 8 } })

      expect(timeline.series(points: :story_points)).to eq(points: at_ticks(5, 8, 8))
    end

    it "counts a work package unchanged since long before the interval" do
      create(:work_package, project:, journals: { sunday - 90.days => {} })

      expect(timeline.series(count: {})).to eq(count: at_ticks(1, 1, 1))
    end

    it "leaves out a journal in effect at no tick" do
      create(:work_package, project:, journals: { monday + 1.hour => {}, monday + 2.hours => { project_id: other_project.id } })

      expect(timeline.series(count: {})).to eq(count: at_ticks(0, 0, 0))
    end

    it "leaves out what the user may not see" do
      create(:work_package, project:, journals: { sunday => {} })

      expect(described_class.new(journals, ticks:, user: create(:user)).series(count: {}))
        .to eq(count: at_ticks(0, 0, 0))
    end

    it "sums fractional values exactly, so that they return to zero once taken away" do
      create(:work_package, project:, journals: { sunday => { estimated_hours: 0.1 },
                                                  tuesday - 1.hour => { project_id: other_project.id } })
      create(:work_package, project:, journals: { sunday => { estimated_hours: 0.2 },
                                                  wednesday - 1.hour => { project_id: other_project.id } })

      expect(timeline.series(hours: :estimated_hours)).to eq(hours: at_ticks(0.3, 0.2, 0.0))
    end

    it "accepts measure names the query uses internally" do
      create(:work_package, project:, journals: { sunday => { story_points: 5 } })

      expect(timeline.series(tick: {}, index: :story_points, tick_index: {}))
        .to eq(tick: at_ticks(1, 1, 1), index: at_ticks(5, 5, 5), tick_index: at_ticks(1, 1, 1))
    end

    it "refuses a measure that is neither a column nor a condition" do
      expect { timeline.series(points: "story_points") }.to raise_error(ArgumentError)
    end

    context "without any ticks" do
      let(:ticks) { [] }

      it { expect(timeline.series(count: {})).to eq(count: {}) }
    end
  end

  describe "journals" do
    shared_let(:project) { create(:project) }
    shared_let(:other_project) { create(:project) }

    shared_let(:included) do
      create(:work_package, project:, journals: { sunday => { story_points: 3 } })
    end
    shared_let(:excluded) do
      create(:work_package, project: other_project, journals: { sunday => { story_points: 99 } })
    end

    let(:journals) { Journal::WorkPackageJournal.where(project_id: project.id) }

    it "excludes journals outside the filter scope" do
      expect(relation.group(:tick).sum(:story_points).values.uniq).to eq [3]
    end

    it "composes with further conditions chained onto the relation" do
      expect(relation.where.not(story_points: 3)).to be_empty
    end

    it "stays usable for an arbitrary aggregate unrelated to story points" do
      expect(relation.group(:tick).count).to eq(monday => 1, tuesday => 1, wednesday => 1)
    end
  end

  describe "historic visibility" do
    shared_let(:visible_project) { create(:project) }
    shared_let(:hidden_project) { create(:project) }
    shared_let(:role) { create(:project_role, permissions: %i[view_work_packages]) }

    let(:user) { create(:user, member_with_roles: { visible_project => role }) }

    context "when the work package moves into a project the user cannot see" do
      shared_let(:work_package) do
        create(:work_package,
               project: hidden_project,
               journals: {
                 sunday => { story_points: 7, project_id: visible_project.id },
                 tuesday - 1.hour => { story_points: 7, project_id: hidden_project.id }
               })
      end

      it "keeps the earlier ticks and drops the later ones" do
        expect(relation.group(:tick).sum(:story_points)).to eq(monday => 7)
      end
    end

    context "when the work package moves out of a project the user cannot see" do
      shared_let(:work_package) do
        create(:work_package,
               project: visible_project,
               journals: {
                 sunday => { story_points: 7, project_id: hidden_project.id },
                 tuesday - 1.hour => { story_points: 7, project_id: visible_project.id }
               })
      end

      it "hides the ticks from while it was out of sight" do
        expect(relation.group(:tick).sum(:story_points)).to eq(tuesday => 7, wednesday => 7)
      end
    end

    context "when the work package is visible only through a share" do
      shared_let(:work_package) do
        create(:work_package, project: hidden_project, journals: { sunday => { story_points: 7 } })
      end

      before do
        create(:work_package_member, entity: work_package, user:, roles: [create(:view_work_package_role)])
      end

      it "counts at every tick, since a share carries no validity period" do
        expect(relation.group(:tick).sum(:story_points))
          .to eq(monday => 7, tuesday => 7, wednesday => 7)
      end
    end

    context "when a shared work package also sits in a project the user can see" do
      shared_let(:work_package) do
        create(:work_package,
               project: visible_project,
               journals: {
                 sunday => { story_points: 7, project_id: hidden_project.id },
                 tuesday - 1.hour => { story_points: 7, project_id: visible_project.id }
               })
      end

      before do
        create(:work_package_member, entity: work_package, user:, roles: [create(:view_work_package_role)])
      end

      it "still counts the ticks from while it was out of sight" do
        expect(relation.group(:tick).sum(:story_points))
          .to eq(monday => 7, tuesday => 7, wednesday => 7)
      end
    end

    context "when the work package is shared with a locked user" do
      shared_let(:work_package) do
        create(:work_package, project: hidden_project, journals: { sunday => { story_points: 7 } })
      end

      let(:user) { create(:user, status: :locked) }

      before do
        create(:work_package_member, entity: work_package, user:, roles: [create(:view_work_package_role)])
      end

      it { is_expected.to be_empty }
    end

    context "with an admin" do
      shared_let(:work_package) do
        create(:work_package, project: hidden_project, journals: { sunday => { story_points: 7 } })
      end

      let(:user) { create(:admin) }

      it "sees every tick regardless of project" do
        expect(relation.group(:tick).sum(:story_points))
          .to eq(monday => 7, tuesday => 7, wednesday => 7)
      end
    end

    context "with an anonymous user and a non-public project" do
      shared_let(:work_package) do
        create(:work_package, project: hidden_project, journals: { sunday => { story_points: 7 } })
      end

      let(:user) { create(:anonymous) }

      it { is_expected.to be_empty }
    end
  end
end
