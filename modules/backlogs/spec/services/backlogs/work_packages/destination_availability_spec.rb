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

RSpec.describe Backlogs::WorkPackages::DestinationAvailability, type: :model do
  shared_let(:type) { create(:type) }
  shared_let(:project) do
    create(:project, types: [type], enabled_module_names: %i[backlogs work_package_tracking])
  end
  shared_let(:user) do
    create(:user, member_with_permissions: {
             project => %i[view_work_packages view_sprints manage_sprint_items]
           })
  end
  shared_let(:readonly_status) { create(:status, :readonly) }

  let!(:later_sprint) do
    create(:sprint, project:, name: "Later", start_date: 2.weeks.from_now, finish_date: 3.weeks.from_now)
  end
  let!(:earlier_sprint) do
    create(:sprint, project:, name: "Earlier", start_date: 1.week.from_now, finish_date: 2.weeks.from_now)
  end
  let!(:completed_sprint) { create(:sprint, :completed, project:) }
  let!(:zulu_bucket) { create(:backlog_bucket, project:, name: "Zulu") }
  let!(:alpha_bucket) { create(:backlog_bucket, project:, name: "Alpha") }
  let!(:foreign_bucket) { create(:backlog_bucket, project: create(:project), name: "Foreign") }

  def availability(work_packages, for_user: user)
    described_class.new(project:, user: for_user, work_packages:)
  end

  describe "destination intersection" do
    it "offers every available project destination to free members in record order" do
      first = create(:work_package, project:, type:)
      second = create(:work_package, project:, type:, sprint: earlier_sprint)

      result = availability([first, second])

      expect(result.sprints).to eq [earlier_sprint, later_sprint]
      expect(result.buckets).to eq [alpha_bucket, zulu_bucket]
      expect(result.refusing(Backlogs::Target::InboxId)).to be_empty
    end

    it "intersects a confined member's current list with a free member", with_ee: %i[readonly_work_packages] do
      confined = create(:work_package, project:, type:, status: readonly_status, sprint: earlier_sprint)
      free = create(:work_package, project:, type:, backlog_bucket: alpha_bucket)

      result = availability([confined, free])

      expect(result.sprints).to eq [earlier_sprint]
      expect(result.buckets).to be_empty
      expect(result.refusing(Backlogs::Target::InboxId)).not_to be_empty
    end

    it "offers nothing when confined members are in different lists", with_ee: %i[readonly_work_packages] do
      first = create(:work_package, project:, type:, status: readonly_status, sprint: earlier_sprint)
      second = create(:work_package, project:, type:, status: readonly_status, backlog_bucket: alpha_bucket)

      result = availability([first, second])

      expect(result.sprints).to be_empty
      expect(result.buckets).to be_empty
      expect(result.refusing(Backlogs::Target::InboxId)).not_to be_empty
    end

    it "omits an all-members-current option without revoking positional reuse" do
      work_packages = create_list(:work_package, 2, project:, type:, sprint: earlier_sprint)
      current_target = Backlogs::Target.for(earlier_sprint)

      result = availability(work_packages)

      expect(result.sprints).to eq [later_sprint]
      expect(result.candidate?(current_target)).to be true
      expect(result.refusing(current_target)).to be_empty
    end

    it "loads read-only status identity in one query for the whole batch",
       with_ee: %i[readonly_work_packages] do
      work_packages = create_list(:work_package, 5, project:, type:, status: readonly_status)
      recorder = ActiveRecord::QueryRecorder.new do
        loaded = WorkPackage.where(id: work_packages.map(&:id)).includes(:status).to_a
        expect(availability(loaded).refusing(Backlogs::Target::InboxId)).to be_empty
      end

      status_queries = recorder.log.grep(/FROM "statuses"/)
      expect(status_queries.size).to eq 1
    end

    it "ignores persisted read-only flags when the feature is unavailable" do
      persisted_readonly_status = create(:status)
      persisted_readonly_status.update_column(:is_readonly, true)
      work_package = create(:work_package, project:, type:, status: persisted_readonly_status)

      expect(availability([work_package]).refusing(Backlogs::Target.for(alpha_bucket))).to be_empty
    end
  end

  it "keeps the invoking member's current destination in the candidate universe" do
    member = create(:work_package, project:, type:, sprint: earlier_sprint)
    result = availability([member])

    expect(result.candidate_sprints).to eq [earlier_sprint, later_sprint]
    expect(result.candidate_buckets).to eq [alpha_bucket, zulu_bucket]
    expect(result.sprints).to eq [later_sprint]
  end

  context "when the sprints are team managed", with_flag: { team_managed_sprints: true } do
    let(:owner) do
      create(:project, types: [type], enabled_module_names: %i[backlogs work_package_tracking],
                       sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                       sprint_management: Projects::SprintSettings::TEAM_MANAGED)
    end
    let(:receiver) do
      create(:project, parent: owner, types: [type], enabled_module_names: %i[backlogs work_package_tracking],
                       sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED)
    end
    let!(:planned_first) do
      create(:sprint, project: owner, name: "Planned first",
                      start_date: Time.zone.today + 7.days, finish_date: Time.zone.today + 20.days)
    end
    let!(:started_second) do
      create(:sprint, project: owner, name: "Started second",
                      start_date: Time.zone.today + 30.days, finish_date: Time.zone.today + 44.days)
    end
    let(:receiver_user) do
      create(:user, member_with_permissions: {
               receiver => %i[view_work_packages view_sprints manage_sprint_items]
             })
    end

    before { create(:sprint_execution, sprint: started_second, project: receiver) }

    it "orders the candidate sprints by the project's state" do
      member = create(:work_package, project: receiver, type:)
      result = described_class.new(project: receiver, user: receiver_user, work_packages: [member])

      expect(result.candidate_sprints).to eq [started_second, planned_first]
    end
  end

  it "checks management permission once while offering both destination kinds" do
    member = create(:work_package, project:, type:)
    result = availability([member])
    allow(user).to receive(:allowed_in_project?).and_call_original

    result.sprints
    result.buckets

    expect(user).to have_received(:allowed_in_project?).with(:manage_sprint_items, project).once
  end

  describe "#inbox?" do
    it "offers the inbox when a member sits elsewhere" do
      result = availability([create(:work_package, project:, type:),
                             create(:work_package, project:, type:, sprint: earlier_sprint)])

      expect(result.inbox?).to be true
    end

    it "omits the inbox when every member is already in it" do
      expect(availability(create_list(:work_package, 2, project:, type:)).inbox?).to be false
    end

    it "omits the inbox when a confined member sits elsewhere", with_ee: %i[readonly_work_packages] do
      confined = create(:work_package, project:, type:, status: readonly_status, sprint: earlier_sprint)

      expect(availability([confined, create(:work_package, project:, type:)]).inbox?).to be false
    end

    it "omits the inbox without manage_sprint_items permission" do
      unauthorized = create(:user, member_with_permissions: {
                              project => %i[view_work_packages view_sprints]
                            })
      member = create(:work_package, project:, type:, sprint: earlier_sprint)

      expect(availability([member], for_user: unauthorized).inbox?).to be false
    end
  end

  describe "authoritative candidates" do
    let(:work_package) { create(:work_package, project:, type:) }

    it "recognizes the inbox without loading sprint or bucket candidates" do
      result = availability([work_package])
      recorder = ActiveRecord::QueryRecorder.new do
        expect(result.candidate?(Backlogs::Target::InboxId)).to be true
      end

      expect(recorder.log.grep(/FROM "(?:sprints|backlog_buckets)"/)).to be_empty
    end

    it "rejects completed or otherwise unassignable sprints" do
      result = availability([work_package])

      expect(result.sprints).not_to include(completed_sprint)
      expect(result.candidate?(Backlogs::Target.for(completed_sprint))).to be false
    end

    it "rejects buckets outside the batch project" do
      result = availability([work_package])

      expect(result.buckets).not_to include(foreign_bucket)
      expect(result.candidate?(Backlogs::Target.for(foreign_bucket))).to be false
    end

    it "rejects every destination without manage_sprint_items permission" do
      unauthorized = create(:user, member_with_permissions: {
                              project => %i[view_work_packages view_sprints]
                            })
      result = availability([work_package], for_user: unauthorized)

      expect(result.sprints).to be_empty
      expect(result.buckets).to be_empty
      expect(result.manage_permission?).to be false
      expect(result.candidate?(Backlogs::Target::InboxId)).to be true
    end
  end
end
