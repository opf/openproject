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
require "contracts/shared/model_contract_shared_context"

RSpec.describe Backlogs::Sprints::StartContract do
  include_context "ModelContract shared context"

  let(:project) { create(:project) }
  let(:user) { create(:user) }
  let(:sprint) { create(:sprint, sprint_status, project:) }
  let(:sprint_status) { :in_planning }
  let(:permissions) { [:start_complete_sprint] }

  subject(:contract) { described_class.new(sprint, user) }

  before do
    mock_permissions_for(user) do |mock|
      mock.allow_in_project(*permissions, project:)
    end
  end

  describe "validation" do
    context "with valid sprint and permissions" do
      it_behaves_like "contract is valid"
    end

    context "without start_complete_sprint permission" do
      let(:permissions) { [:view_work_packages] }

      it_behaves_like "contract user is unauthorized"
    end

    context "when sprint is active" do
      let(:sprint_status) { :active }

      it_behaves_like "contract is invalid", status: :must_be_in_planning
    end

    context "when sprint is completed" do
      let(:sprint_status) { :completed }

      it_behaves_like "contract is invalid", status: :must_be_in_planning
    end

    context "when the sprint has no start date" do
      let(:sprint) { create(:sprint, sprint_status, project:, start_date: nil) }

      it_behaves_like "contract is invalid", base: :dates_required
    end

    context "when the sprint has no finish date" do
      let(:sprint) { create(:sprint, sprint_status, project:, finish_date: nil) }

      it_behaves_like "contract is invalid", base: :dates_required
    end

    context "when the sprint's finish date is in the past" do
      let(:sprint) do
        create(:sprint, sprint_status, project:,
                                       start_date: 2.weeks.ago.to_date, finish_date: Date.yesterday)
      end

      it_behaves_like "contract is invalid", status: :finish_date_in_past
    end

    context "when the sprint finishes today" do
      let(:sprint) do
        create(:sprint, sprint_status, project:,
                                       start_date: 2.weeks.ago.to_date, finish_date: Time.zone.today)
      end

      it_behaves_like "contract is valid"
    end

    context "when the date is already past in the user's time zone but not in UTC" do
      let(:user) { create(:user, preferences: { time_zone: "Pacific/Auckland" }) }
      let(:sprint) do
        create(:sprint, sprint_status, project:,
                                       start_date: Date.new(2026, 11, 5), finish_date: Date.new(2026, 11, 19))
      end

      # 2026-11-19 20:00 UTC is already 2026-11-20 in Auckland (UTC+13).
      before { travel_to(Time.utc(2026, 11, 19, 20, 0)) }

      it_behaves_like "contract is invalid", status: :finish_date_in_past
    end

    context "when another active sprint exists in the project" do
      before do
        create(:sprint, :active, project:)
      end

      it_behaves_like "contract is invalid", status: :only_one_active_sprint_allowed

      context "when the project allows multiple active sprints" do
        before { project.update!(allow_multiple_active_sprints: true) }

        it_behaves_like "contract is valid"
      end
    end

    context "when an active sprint exists in a different, unrelated project" do
      before do
        create(:sprint, :active, project: create(:project))
      end

      it_behaves_like "contract is valid"
    end

    context "when an active sprint is shared into the project from a share_subprojects ancestor" do
      let(:parent) { create(:project, sprint_sharing: "share_subprojects") }
      let(:project) { create(:project, parent:, sprint_sharing: "receive_shared") }

      before do
        create(:sprint, :active, project: parent)
      end

      it_behaves_like "contract is invalid",
                      status: %i[only_one_active_sprint_allowed cannot_start_while_receiving_shared_sprints]

      context "when the project allows multiple active sprints" do
        before { project.update!(allow_multiple_active_sprints: true) }

        it_behaves_like "contract is invalid", status: :cannot_start_while_receiving_shared_sprints
      end
    end

    context "when the project is receiving shared sprints" do
      let(:parent) { create(:project, sprint_sharing: "share_subprojects") }
      let(:project) { create(:project, parent:, sprint_sharing: "receive_shared") }

      it_behaves_like "contract is invalid", status: :cannot_start_while_receiving_shared_sprints

      context "when the project allows multiple active sprints" do
        before { project.update!(allow_multiple_active_sprints: true) }

        it_behaves_like "contract is invalid", status: :cannot_start_while_receiving_shared_sprints
      end
    end

    context "when a receiving project is given while the sprints are centrally managed",
            with_flag: { team_managed_sprints: true } do
      let(:project) { create(:project, sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS) }
      let(:team) { create(:project, parent: project, sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED) }

      subject(:contract) { described_class.new(sprint, user, options: { project: team }) }

      it_behaves_like "contract is valid"

      context "with the permission only in the receiving project" do
        before do
          mock_permissions_for(user) do |mock|
            mock.allow_in_project(*permissions, project: team)
          end
        end

        it_behaves_like "contract user is unauthorized"
      end
    end

    context "when the sprints are team managed", with_flag: { team_managed_sprints: true } do
      let(:owner) do
        create(:project, sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                         sprint_management: Projects::SprintSettings::TEAM_MANAGED)
      end
      let(:team) { create(:project, parent: owner, sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED) }
      let(:sprint) { create(:sprint, sprint_status, project: owner) }
      let(:project) { team }

      subject(:contract) { described_class.new(sprint, user, options: { project: team }) }

      it_behaves_like "contract is valid"

      context "with the permission only in the owning project" do
        before do
          mock_permissions_for(user) do |mock|
            mock.allow_in_project(*permissions, project: owner)
          end
        end

        it_behaves_like "contract user is unauthorized"
      end

      context "when started by the owning project itself" do
        let(:project) { owner }

        subject(:contract) { described_class.new(sprint, user, options: { project: owner }) }

        it_behaves_like "contract is valid"
      end

      context "when the project already started the sprint" do
        before { create(:sprint_execution, sprint:, project: team) }

        it_behaves_like "contract is invalid", status: :must_be_in_planning
      end

      context "when the project already completed the sprint" do
        before { create(:sprint_execution, :completed, sprint:, project: team) }

        it_behaves_like "contract is invalid", status: :must_be_in_planning
      end

      context "when another project started the sprint" do
        before { create(:sprint_execution, sprint:, project: owner) }

        it_behaves_like "contract is valid"
      end

      context "when the sprint is active centrally" do
        let(:sprint_status) { :active }

        it_behaves_like "contract is valid"
      end

      context "when the project runs another sprint of the owner" do
        before { create(:sprint_execution, sprint: create(:sprint, project: owner), project: team) }

        it_behaves_like "contract is invalid", status: :only_one_active_sprint_allowed
      end

      context "when another project runs another sprint of the owner" do
        before { create(:sprint_execution, sprint: create(:sprint, project: owner), project: owner) }

        it_behaves_like "contract is valid"
      end

      context "when another sprint of the owner is active centrally" do
        before { create(:sprint, :active, project: owner) }

        it_behaves_like "contract is valid"
      end

      context "when the sprint has no dates" do
        let(:sprint) { create(:sprint, sprint_status, project: owner, start_date: nil, finish_date: nil) }

        it_behaves_like "contract is invalid", base: :dates_required
      end

      context "when the project does not receive the sprint" do
        let(:project) { create(:project) }

        subject(:contract) { described_class.new(sprint, user, options: { project: }) }

        it_behaves_like "contract is invalid", status: :not_received_by_project
      end
    end
  end

  describe ".can_start_or_complete?" do
    let(:owner) do
      create(:project, sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                       sprint_management: Projects::SprintSettings::TEAM_MANAGED)
    end
    let(:team) { create(:project, parent: owner, sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED) }
    let(:sprint) { create(:sprint, project: owner) }
    let(:project) { team }

    context "when the sprints are team managed", with_flag: { team_managed_sprints: true } do
      it "checks the permission in the given project" do
        expect(described_class.can_start_or_complete?(user:, sprint:, project: team)).to be(true)
        expect(described_class.can_start_or_complete?(user:, sprint:, project: owner)).to be(false)
      end
    end

    context "when the sprints are centrally managed", with_flag: { team_managed_sprints: false } do
      it "checks the permission in the owning project" do
        expect(described_class.can_start_or_complete?(user:, sprint:, project: team)).to be(false)
      end
    end
  end
end
