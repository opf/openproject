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

RSpec.describe Backlogs::Sprints::ResolveLeftoverContract do
  include_context "ModelContract shared context"

  shared_let(:project) { create(:project) }
  shared_let(:leftover_sprint) { create(:sprint, project: create(:project)) }
  shared_let(:regular_sprint) { create(:sprint, project:) }

  let(:user) { create(:user) }
  let(:permissions) { %i[view_sprints manage_sprint_items] }
  let(:sprint) { leftover_sprint }
  let(:destination) { Backlogs::Sprints::ResolveLeftoverService::Destination.new(sprint: regular_sprint, at_bottom: false) }

  subject(:contract) { described_class.new(sprint, user, options: { project:, destination: }) }

  before do
    create(:work_package, project:, sprint: leftover_sprint)
    mock_permissions_for(user) do |mock|
      mock.allow_in_project(*permissions, project:)
    end
  end

  describe "validation" do
    context "when moving the work packages to a sprint of the project" do
      it_behaves_like "contract is valid"
    end

    context "when moving the work packages to the backlog" do
      let(:destination) { Backlogs::Sprints::ResolveLeftoverService::Destination.new(sprint: nil, at_bottom: true) }

      it_behaves_like "contract is valid"
    end

    context "without the manage_sprint_items permission" do
      let(:permissions) { %i[view_sprints] }

      it_behaves_like "contract user is unauthorized"
    end

    context "when the sprint is not a leftover in the project" do
      let(:sprint) { regular_sprint }

      it_behaves_like "contract is invalid", base: :not_leftover
    end

    context "without a destination" do
      let(:destination) { nil }

      it_behaves_like "contract is invalid", base: :invalid_target
    end

    context "when the destination is a leftover sprint itself" do
      let(:destination) { Backlogs::Sprints::ResolveLeftoverService::Destination.new(sprint: leftover_sprint, at_bottom: false) }

      it_behaves_like "contract is invalid", base: :invalid_target
    end
  end
end
