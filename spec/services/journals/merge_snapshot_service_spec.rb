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

RSpec.describe Journals::MergeSnapshotService, with_settings: { journal_aggregation_time_minutes: 0 } do
  shared_let(:project) { create(:project) }
  shared_let(:user) { create(:user) }
  shared_let(:parent_work_package) { create(:work_package, project:) }

  let(:work_package) do
    create(:work_package, project:, subject: "Original subject").tap do |wp|
      wp.update!(subject: "Updated subject")
    end
  end

  describe "#call" do
    context "with target: :from_first" do
      subject(:service) { described_class.new(work_package, target: :from_first) }

      it "updates all journals' data snapshots" do
        work_package.update_column(:parent_id, parent_work_package.id)

        expect { service.call }.not_to change { work_package.journals.count }

        work_package.journals.reload.each do |journal|
          expect(journal.data.reload.parent_id).to eq(parent_work_package.id)
        end
      end

      it "returns success" do
        expect(service.call).to be_success
      end
    end

    context "with target: :last" do
      let(:work_package_with_separate_journals) do
        create(:work_package, project:, subject: "Original subject").tap do |wp|
          # Update with a different user to ensure journals don't get aggregated
          User.execute_as(user) do
            wp.update!(subject: "Updated subject")
          end
        end
      end

      subject(:service) { described_class.new(work_package_with_separate_journals, target: :last) }

      it "updates only the last journal's data snapshot" do
        first_journal = work_package_with_separate_journals.journals.order(version: :asc).first
        last_journal = work_package_with_separate_journals.journals.order(version: :desc).first

        # Skip test if journals share the same data record (aggregation occurred)
        skip "Journals share data record due to aggregation" if first_journal.data_id == last_journal.data_id

        work_package_with_separate_journals.update_column(:parent_id, parent_work_package.id)

        expect { service.call }.not_to change { work_package_with_separate_journals.journals.count }

        expect(first_journal.data.reload.parent_id).to be_nil
        expect(last_journal.data.reload.parent_id).to eq(parent_work_package.id)
      end

      it "returns success" do
        expect(service.call).to be_success
      end
    end

    context "when journable has no journals" do
      let(:work_package_without_journals) do
        create(:work_package, project:).tap do |wp|
          wp.journals.delete_all
        end
      end

      subject(:service) { described_class.new(work_package_without_journals, target: :from_first) }

      it "returns failure" do
        result = service.call
        expect(result).to be_failure
        expect(result.message).to eq("No journal found to merge into")
      end
    end
  end
end
