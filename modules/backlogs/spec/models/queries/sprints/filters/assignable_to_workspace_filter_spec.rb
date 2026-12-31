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

RSpec.describe Queries::Sprints::Filters::AssignableToWorkspaceFilter do
  it_behaves_like "basic query filter" do
    let(:class_key) { :assignable_to_workspace }
    let(:human_name) { Sprint.human_attribute_name(:assignable_to_workspace) }
    let(:type) { :list }
    let(:model) { Sprint }
  end

  describe "#apply_to" do
    shared_let(:project) { create(:project) }
    shared_let(:own_sprint) { create(:sprint, project:) }
    shared_let(:completed_sprint) { create(:sprint, :completed, project:) }
    shared_let(:leftover_sprint) { create(:sprint, project: create(:project)) }
    shared_let(:invisible_project) { create(:project) }
    shared_let(:invisible_sprint) { create(:sprint, project: invisible_project) }

    current_user { create(:user, member_with_permissions: { project => %i[view_sprints] }) }

    let(:instance) { described_class.create!(name: :assignable_to_workspace, operator: "=", values: [project.id.to_s]) }

    before { create(:work_package, project:, sprint: leftover_sprint) }

    it "keeps only the open sprints of the workspace's sprint source" do
      expect(instance.apply_to(Sprint.all)).to contain_exactly(own_sprint)
    end

    context "when the user can see the workspace but not its sprints" do
      current_user { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }

      it "returns no sprints" do
        expect(instance.apply_to(Sprint.all)).to be_empty
      end
    end

    it "ignores workspaces the user cannot see" do
      filter = described_class.create!(name: :assignable_to_workspace, operator: "=", values: [invisible_project.id.to_s])

      expect(filter.apply_to(Sprint.all)).to be_empty
    end
  end
end
