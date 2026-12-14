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

    context "when the category is not saved" do
      let!(:uncategorized_work_package) { create(:work_package, project:) }

      it "leaves work packages without a category untouched" do
        target = create(:category, project:)

        expect { described_class.new(project:, name: "x").destroy(target) }
          .not_to change { uncategorized_work_package.reload.categories.to_a }.from([])
      end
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

    context "when journaling", with_settings: { journal_aggregation_time_minutes: 0 } do
      current_user { create(:admin) }

      let(:other_category) { create(:category, project:) }

      def journaled_category_ids(work_package)
        Journal::WorkPackageCategoryJournal.where(journal: work_package.reload.last_journal).pluck(:category_id)
      end

      def destroy_and_journalize(category, *)
        perform_enqueued_jobs { category.destroy(*) }
      end

      shared_examples "a journaled category deletion" do
        it "journals the removal once, authored by the current user" do
          expect { destroy_and_journalize(created_category) }
            .to change { work_package.journals.count }.by(1)

          expect(work_package.reload.last_journal.user).to eq User.current
          expect(journaled_category_ids(work_package)).to be_empty
        end

        it "journals the change to the category it reassigns to" do
          destroy_and_journalize(created_category, other_category)

          expect(work_package.reload.last_journal.details["categories"])
            .to eq [created_category.id.to_s, other_category.id.to_s]
          expect(journaled_category_ids(work_package)).to contain_exactly(other_category.id)
        end

        it "journals a work package that only has the single-value category set" do
          WorkPackageCategory.where(work_package:).delete_all

          expect { destroy_and_journalize(created_category) }
            .to change { work_package.journals.count }.by(1)
        end
      end

      context "when a work package does not have the category" do
        let!(:unaffected_work_package) { create(:work_package, project:) }

        it "does not journal it" do
          expect { destroy_and_journalize(created_category) }
            .not_to change { unaffected_work_package.journals.count }
        end
      end

      context "when reassigning to the category itself" do
        it "journals the removal" do
          expect { destroy_and_journalize(created_category, created_category) }
            .to change { work_package.journals.count }.by(1)

          expect(journaled_category_ids(work_package)).to be_empty
        end
      end

      context "when deleting a category" do
        before { clear_enqueued_jobs }

        it "enqueues only the journalization job for the affected work packages and the current user" do
          created_category.destroy(other_category)

          expect(enqueued_jobs.pluck("job_class")).to eq ["Categories::JournalizeDeletionJob"]
          expect(Categories::JournalizeDeletionJob)
            .to have_been_enqueued.with(work_package_ids: [work_package.id], user_id: User.current.id)
        end

        it "enqueues nothing when no work package has the category" do
          create(:category, project:).destroy

          expect(enqueued_jobs).to be_empty
        end
      end

      context "when the work package holds invalid data" do
        before { work_package.update_column(:estimated_hours, -1) }

        it "reassigns it to the target category and journals the change once" do
          expect { destroy_and_journalize(created_category, other_category) }
            .to change { work_package.journals.count }.by(1)

          expect(journaled_category_ids(work_package)).to contain_exactly(other_category.id)
        end
      end

      context "with multiple categories disabled",
              with_flag: { work_package_multiple_categories: false },
              with_settings: { work_package_multiple_categories: false } do
        it_behaves_like "a journaled category deletion"
      end

      context "with multiple categories enabled",
              with_flag: { work_package_multiple_categories: true },
              with_settings: { work_package_multiple_categories: true } do
        it_behaves_like "a journaled category deletion"

        context "when the work package already has the category it reassigns to" do
          before do
            work_package.category_ids_replacements = [created_category.id, other_category.id]
            work_package.save!
          end

          it "journals the removal only" do
            destroy_and_journalize(created_category, other_category)

            expect(work_package.reload.last_journal.details["categories"])
              .to eq [[created_category.id, other_category.id].sort.join(","), other_category.id.to_s]
            expect(journaled_category_ids(work_package)).to contain_exactly(other_category.id)
          end
        end
      end
    end
  end
end
