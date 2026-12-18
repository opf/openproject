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

RSpec.describe Category do
  let(:project) { create(:project) }
  let(:created_category) { create(:category, project:, assigned_to: assignee) }
  let(:assignee) { nil }

  describe "associations" do
    subject { described_class.new }

    it { is_expected.to have_many(:work_package_categories).dependent(:delete_all) }
    it { is_expected.to have_many(:categorized_work_packages).through(:work_package_categories).source(:work_package) }
  end

  describe ".eligible_default_assignees" do
    let(:assignee) { create(:user, member_with_permissions: { project => %i[view_work_packages work_package_assigned] }) }
    let(:other_project) { create(:project) }
    let(:foreign_assignee) do
      create(:user, member_with_permissions: { project => %i[view_work_packages work_package_assigned],
                                               other_project => %i[view_work_packages work_package_assigned] })
    end
    let(:foreign_category) { create(:category, project: other_project, assigned_to: foreign_assignee) }

    it "ignores categories of other projects" do
      expect(described_class.eligible_default_assignees([created_category.id, foreign_category.id], project))
        .to contain_exactly(assignee)
    end
  end

  describe ".sole_eligible_default_assignee" do
    let(:member_permissions) { %i[view_work_packages work_package_assigned] }
    let!(:alice) { create(:user, member_with_permissions: { project => member_permissions }) }
    let!(:bob) { create(:user, member_with_permissions: { project => member_permissions }) }
    let(:categories) { [] }

    subject { described_class.sole_eligible_default_assignee(categories.map(&:id), project) }

    context "with one category with an eligible default assignee" do
      let(:categories) { [create(:category, project:, assigned_to: alice)] }

      it { is_expected.to eq(alice) }
    end

    context "with two categories sharing the same default assignee" do
      let(:categories) { create_list(:category, 2, project:, assigned_to: alice) }

      it { is_expected.to eq(alice) }
    end

    context "with two categories with different default assignees" do
      let(:categories) { [create(:category, project:, assigned_to: alice), create(:category, project:, assigned_to: bob)] }

      it { is_expected.to be_nil }
    end

    context "without categories" do
      it { is_expected.to be_nil }
    end
  end

  describe "#create" do
    it "is creatable and takes the attributes" do
      category = described_class.create project:, name: "New category"

      expect(category.attributes.slice("project_id", "name"))
        .to eq("project_id" => project.id, "name" => "New category")
    end

    context "with a group assignment" do
      let(:group) do
        create(:group,
               member_with_permissions: { project => [] })
      end
      let(:assignee) { group }

      it "allows to assign groups" do
        expect(created_category.assigned_to)
          .to eq group
      end
    end
  end

  describe "#destroy" do
    let!(:work_package) { create(:work_package, project:, category: created_category) }

    it "nullifies existing assignments to a work package" do
      created_category.destroy

      expect(work_package.reload.category_id)
        .to be_nil
    end

    it "allows reassigning to a different category" do
      other_category = create(:category, project:)

      created_category.destroy(other_category)

      expect(work_package.reload.category)
        .to eq other_category
    end

    it "removes the category from the join table" do
      created_category.destroy

      expect(work_package.reload.categories).to be_empty
    end

    it "moves the join table rows to the category it reassigns to" do
      other_category = create(:category, project:)

      created_category.destroy(other_category)

      expect(work_package.reload.categories).to contain_exactly(other_category)
    end

    it "does not duplicate a category the work package already has when reassigning" do
      other_category = create(:category, project:)
      WorkPackageCategory.create!(work_package:, category: other_category)

      created_category.destroy(other_category)

      expect(work_package.reload.categories).to eq [other_category]
    end

    context "with multiple categories on the work package" do
      let(:created_category) { create(:category, project:, name: "Bbb") }
      let(:remaining_category) { create(:category, project:, name: "Ccc") }

      before do
        work_package.category_ids_replacements = [created_category.id, remaining_category.id]
        work_package.save!
      end

      it "moves the category id to the first remaining category" do
        created_category.destroy

        expect(work_package.reload.category_id).to eq remaining_category.id
        expect(work_package.categories).to contain_exactly(remaining_category)
      end

      it "sets the category id to the first category after reassigning" do
        target = create(:category, project:, name: "Zzz")

        created_category.destroy(target)

        expect(work_package.reload.category_id).to eq remaining_category.id
        expect(work_package.categories).to contain_exactly(remaining_category, target)
      end

      it "updates the category id when a further category is reassigned to one that comes first" do
        target = create(:category, project:, name: "Aaa")

        remaining_category.destroy(target)

        expect(work_package.reload.category_id).to eq target.id
        expect(work_package.categories).to contain_exactly(created_category, target)
      end

      it "keeps the category id when a further category is deleted" do
        remaining_category.destroy

        expect(work_package.reload.category_id).to eq created_category.id
        expect(work_package.categories).to contain_exactly(created_category)
      end

      it "sets each work package's own first category after reassigning" do
        other_work_package = create(:work_package, project:)
        other_work_package.category_ids_replacements = [remaining_category.id]
        other_work_package.save!
        target = create(:category, project:, name: "Zzz")

        remaining_category.destroy(target)

        expect(work_package.reload.category_id).to eq created_category.id
        expect(other_work_package.reload.category_id).to eq target.id
      end
    end
  end
end
