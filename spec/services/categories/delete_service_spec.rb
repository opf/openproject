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
require "services/base_services/behaves_like_delete_service"

RSpec.describe Categories::DeleteService, with_settings: { journal_aggregation_time_minutes: 0 } do
  it_behaves_like "BaseServices delete service" do
    before { allow(model_instance).to receive(:lock!) }
  end

  describe "with a real service call" do
    shared_let(:project) { create(:project) }
    shared_let(:user) { create(:user, member_with_permissions: { project => %i[manage_categories view_work_packages] }) }

    let(:category) { create(:category, project:) }
    let(:other_category) { create(:category, project:) }
    let!(:work_package) { create(:work_package, project:, category:) }
    let(:service) { described_class.new(user:, model: category) }

    def journaled_category_ids(work_package)
      Journal::WorkPackageCategoryJournal.where(journal: work_package.reload.last_journal).pluck(:category_id)
    end

    def last_cause(work_package)
      work_package.reload.last_journal.cause
    end

    def call_and_journalize(**)
      perform_enqueued_jobs { service.call(**) }
    end

    describe "enqueueing" do
      before { clear_enqueued_jobs }

      context "when a work package has the category" do
        it "enqueues a single journalization job for it, on behalf of the service user" do
          service.call

          expect(enqueued_jobs.pluck("job_class")).to eq ["Categories::JournalizeDeletionJob"]
          expect(Categories::JournalizeDeletionJob)
            .to have_been_enqueued.with(work_package_ids: [work_package.id],
                                        category_id: category.id,
                                        category_name: category.name,
                                        user_id: user.id)
        end
      end

      context "when more work packages have the category than fit in one job" do
        before do
          stub_const("#{described_class}::WORK_PACKAGES_PER_JOB", 1)
          create(:work_package, project:, category:)
        end

        it "enqueues one job per slice" do
          service.call

          expect(Categories::JournalizeDeletionJob).to have_been_enqueued.exactly(2).times
        end
      end

      context "when no work package has the category" do
        let(:service) { described_class.new(user:, model: create(:category, project:)) }

        it "enqueues nothing" do
          service.call

          expect(enqueued_jobs).to be_empty
        end
      end

      context "when a concurrent request already deleted the category" do
        before { Category.where(id: category.id).delete_all }

        it "succeeds without enqueueing anything" do
          expect(service.call).to be_success
          expect(enqueued_jobs).to be_empty
        end
      end

      context "without the permission" do
        let(:service) { described_class.new(user: create(:user), model: category) }
        let!(:result) { service.call }

        it "fails as unauthorized" do
          expect(result).to be_failure
          expect(result.errors.symbols_for(:base)).to include(:error_unauthorized)
        end

        it "keeps the category" do
          expect(Category.where(id: category.id)).to exist
        end

        it "enqueues nothing" do
          expect(enqueued_jobs).to be_empty
        end
      end
    end

    describe "journaling" do
      shared_examples "a journaled category deletion" do
        context "when deleting the category" do
          it "journals the removal once, authored by the service user" do
            expect { call_and_journalize }
              .to change { work_package.journals.count }.by(1)

            expect(work_package.reload.last_journal.user).to eq user
            expect(journaled_category_ids(work_package)).to be_empty
          end

          it "records the category as the cause" do
            call_and_journalize

            expect(last_cause(work_package))
              .to eq("type" => "category_deleted", "category_ids" => [category.id], "category_names" => [category.name])
          end
        end

        context "when reassigning to another category" do
          it "journals the change to that category" do
            call_and_journalize(reassign_to: other_category)

            expect(work_package.reload.last_journal.details["categories"])
              .to eq [category.id.to_s, other_category.id.to_s]
            expect(journaled_category_ids(work_package)).to contain_exactly(other_category.id)
          end

          it "records the deleted category as the cause" do
            call_and_journalize(reassign_to: other_category)

            expect(last_cause(work_package))
              .to eq("type" => "category_deleted", "category_ids" => [category.id], "category_names" => [category.name])
          end
        end
      end

      context "when the work package only has the single-value category set" do
        before { WorkPackageCategory.where(work_package:).delete_all }

        it "journals the removal" do
          expect { call_and_journalize }
            .to change { work_package.journals.count }.by(1)
        end
      end

      context "when the work package only has the category in the join table" do
        before { work_package.update_column(:category_id, nil) }

        it "journals the removal" do
          expect { call_and_journalize }
            .to change { work_package.journals.count }.by(1)
        end
      end

      context "when a work package does not have the category" do
        let!(:unaffected_work_package) { create(:work_package, project:) }

        it "does not journal it" do
          expect { call_and_journalize }
            .not_to change { unaffected_work_package.journals.count }
        end
      end

      context "when reassigning to the category itself" do
        it "journals the removal" do
          expect { call_and_journalize(reassign_to: category) }
            .to change { work_package.journals.count }.by(1)

          expect(journaled_category_ids(work_package)).to be_empty
        end
      end

      context "when the work package holds invalid data" do
        before { work_package.update_column(:estimated_hours, -1) }

        it "reassigns it to the target category and journals the change once" do
          expect { call_and_journalize(reassign_to: other_category) }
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

        context "when the same user deletes two categories of the work package in sequence",
                with_settings: { journal_aggregation_time_minutes: 5 } do
          before do
            work_package.category_ids_replacements = [category.id, other_category.id]
            work_package.save!
          end

          it "keeps both names in one journal" do
            expected = { "type" => "category_deleted",
                         "category_ids" => [category.id, other_category.id],
                         "category_names" => [category.name, other_category.name] }

            call_and_journalize
            perform_enqueued_jobs { described_class.new(user:, model: other_category).call }

            expect(last_cause(work_package)).to eq(expected)
          end
        end

        context "when the work package already has the category it reassigns to" do
          before do
            work_package.category_ids_replacements = [category.id, other_category.id]
            work_package.save!
          end

          it "journals the removal only" do
            call_and_journalize(reassign_to: other_category)

            expect(work_package.reload.last_journal.details["categories"])
              .to eq [[category.id, other_category.id].sort.join(","), other_category.id.to_s]
            expect(journaled_category_ids(work_package)).to contain_exactly(other_category.id)
          end
        end
      end
    end
  end
end
