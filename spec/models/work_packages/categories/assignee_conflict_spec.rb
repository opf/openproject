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

RSpec.describe WorkPackages::Categories::AssigneeConflict do
  shared_let(:project) { create(:project) }
  shared_let(:assignable) { %i[view_work_packages work_package_assigned] }
  shared_let(:alice) { create(:user, firstname: "Alice", member_with_permissions: { project => assignable }) }
  shared_let(:bob) { create(:user, firstname: "Bob", member_with_permissions: { project => assignable }) }
  shared_let(:viewer) { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }

  let(:current_assignee) { nil }
  let(:categories) { [] }
  let(:category_in_other_project) do
    other = create(:project)
    other_member = create(:user, member_with_permissions: { other => assignable })
    category_for(other_member, in_project: other)
  end

  subject(:conflict) do
    described_class.new(project:, category_ids: categories.map(&:id), assignee: current_assignee)
  end

  def category_for(assignee, name: "Category #{SecureRandom.hex(3)}", in_project: project)
    create(:category, project: in_project, name:, assigned_to: assignee)
  end

  def category_without_assignee
    create(:category, project:).tap { it.update_column(:assigned_to_id, nil) }
  end

  describe "#resolution" do
    context "without an assignee" do
      context "when no category has a default assignee" do
        let(:categories) { [category_without_assignee] }

        it { expect(conflict.resolution).to eq(:none) }
      end

      context "when all default assignees are the same principal" do
        let(:categories) { [category_for(alice), category_for(alice)] }

        it "assigns silently" do
          expect(conflict.resolution).to eq(:assign)
          expect(conflict.default_assignee).to eq(alice)
        end
      end

      context "when the default assignees differ" do
        let(:categories) { [category_for(alice), category_for(bob)] }

        it { expect(conflict.resolution).to eq(:ask) }
      end

      context "when the only differing default assignee is not assignable" do
        let(:categories) { [category_for(alice), category_for(viewer)] }

        it { expect(conflict.resolution).to eq(:assign) }
      end

      context "when the category belongs to another project" do
        let(:categories) { [category_in_other_project] }

        it { expect(conflict.resolution).to eq(:none) }
      end
    end

    context "with an assignee" do
      let(:current_assignee) { alice }

      context "when every default assignee is the current assignee" do
        let(:categories) { [category_for(alice)] }

        it { expect(conflict.resolution).to eq(:none) }
      end

      context "when the current assignee and another principal are default assignees" do
        let(:categories) { [category_for(alice), category_for(bob)] }

        it { expect(conflict.resolution).to eq(:ask) }
      end

      context "when a single category has a different default assignee" do
        let(:categories) { [category_for(bob)] }

        it { expect(conflict.resolution).to eq(:ask) }
      end

      context "when the different default assignee is not assignable" do
        let(:categories) { [category_for(viewer)] }

        it { expect(conflict.resolution).to eq(:none) }
      end
    end
  end

  describe "#candidates" do
    let(:categories) { [category_for(bob, name: "Zeta"), category_for(alice, name: "Beta"), category_for(bob, name: "Alpha")] }

    it "groups category names per distinct assignee, led by the alphabetically first category" do
      expect(conflict.candidates.map { [it.assignee, it.category_names] })
        .to eq([[bob, %w[Alpha Zeta]], [alice, %w[Beta]]])
    end

    context "with an assignee that is also a default assignee" do
      let(:current_assignee) { alice }

      it "excludes the current assignee" do
        expect(conflict.candidates.map(&:assignee)).to eq([bob])
      end

      it "keeps listing the category among the suggestions" do
        expect(conflict.suggestions.map(&:assignee)).to include(alice)
      end
    end
  end
end
