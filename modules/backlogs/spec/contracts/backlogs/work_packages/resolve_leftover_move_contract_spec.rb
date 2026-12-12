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

RSpec.describe Backlogs::WorkPackages::ResolveLeftoverMoveContract do
  include_context "ModelContract shared context"

  shared_let(:project) { create(:project) }
  shared_let(:user) { create(:user, member_with_permissions: { project => %i[view_sprints] }) }
  shared_let(:leftover_sprint) { create(:sprint, project: create(:project)) }
  shared_let(:work_package) { create(:work_package, project:, sprint: leftover_sprint) }

  subject(:contract) { described_class.new(work_package, user) }

  context "when moving the work package to the backlog" do
    before { work_package.sprint = nil }

    it_behaves_like "contract is valid"
  end

  context "when moving the work package to a sprint of the project" do
    before { work_package.sprint = create(:sprint, project:) }

    it_behaves_like "contract is valid"
  end

  context "when moving the work package to another leftover sprint" do
    before do
      other_leftover_sprint = create(:sprint, project: create(:project))
      create(:work_package, project:, sprint: other_leftover_sprint)
      work_package.sprint = other_leftover_sprint
    end

    it_behaves_like "contract is invalid", sprint: :not_assignable
  end
end
