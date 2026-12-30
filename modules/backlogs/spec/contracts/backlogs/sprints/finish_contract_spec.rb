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

RSpec.describe Backlogs::Sprints::FinishContract do
  include_context "ModelContract shared context"

  let(:project) { build_stubbed(:project) }
  let(:user) { build_stubbed(:user) }
  let(:sprint) { build_stubbed(:sprint, sprint_status, project:) }
  let(:sprint_status) { :active }
  let(:unfinished_count) { 0 }
  let(:permissions) { [:start_complete_sprint] }

  subject(:contract) { described_class.new(sprint, user) }

  before do
    mock_permissions_for(user) do |mock|
      mock.allow_in_project(*permissions, project:)
    end

    allow(sprint)
      .to receive_message_chain(:work_packages, :without_status_considered_closed, :count) # rubocop:disable RSpec/MessageChain
            .and_return(unfinished_count)
  end

  describe "validation" do
    context "with an active sprint, permission, and no unfinished work packages" do
      it_behaves_like "contract is valid"
    end

    context "when the sprint is not active" do
      let(:sprint_status) { :in_planning }

      it_behaves_like "contract is invalid", status: :not_active
    end

    context "when the sprint is completed" do
      let(:sprint_status) { :completed }

      it_behaves_like "contract is invalid", status: :not_active
    end

    context "when the user does not have start_complete_sprint permission" do
      let(:permissions) { [:view_work_packages] }

      it_behaves_like "contract is invalid", base: :error_unauthorized
    end

    context "when the user has no permissions in the project" do
      let(:permissions) { [] }

      it_behaves_like "contract is invalid", base: :error_unauthorized
    end

    context "when the sprint has unfinished work packages" do
      let(:unfinished_count) { 3 }

      it_behaves_like "contract is invalid", base: :unfinished_work_packages
    end

    context "when the user is an admin without explicit project permission" do
      let(:user) { build_stubbed(:admin) }
      let(:permissions) { [] }

      it_behaves_like "contract is valid"
    end

    context "when the sprints are team managed", with_flag: { team_managed_sprints: true } do
      let(:owner) do
        create(:project, sprint_sharing: Projects::SprintSettings::SHARE_SUBPROJECTS,
                         sprint_management: Projects::SprintSettings::TEAM_MANAGED)
      end
      let(:team) { create(:project, parent: owner, sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED) }
      let(:other_team) { create(:project, parent: owner, sprint_sharing: Projects::SprintSettings::RECEIVE_SHARED) }
      let(:sprint) { create(:sprint, :in_planning, project: owner) }
      let(:project) { team }

      subject(:contract) { described_class.new(sprint, user, options: { project: team }) }

      before do
        allow(sprint).to receive(:work_packages).and_call_original
        create(:sprint_execution, sprint:, project: team)
      end

      it_behaves_like "contract is valid"

      context "with the permission only in the owning project" do
        before do
          mock_permissions_for(user) do |mock|
            mock.allow_in_project(*permissions, project: owner)
          end
        end

        it_behaves_like "contract is invalid", base: :error_unauthorized
      end

      context "when only another project started the sprint" do
        subject(:contract) { described_class.new(sprint, user, options: { project: other_team }) }

        let(:project) { other_team }

        it_behaves_like "contract is invalid", status: :not_active
      end

      context "when the project already completed the sprint" do
        before { sprint.executions.find_by(project: team).update!(completed_at: Time.zone.now) }

        it_behaves_like "contract is invalid", status: :not_active
      end

      context "when the project has unfinished work packages in the sprint" do
        before { create(:work_package, project: team, sprint:) }

        it_behaves_like "contract is invalid", base: :unfinished_work_packages
      end

      context "when only another project has unfinished work packages in the sprint" do
        before { create(:work_package, project: other_team, sprint:) }

        it_behaves_like "contract is valid"
      end

      context "when the project no longer receives the sprint" do
        let(:team) { create(:project) }

        it_behaves_like "contract is valid"
      end
    end
  end
end
