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

RSpec.shared_examples "consecutive record deletions within aggregation time" do
  describe "consecutive deletions within aggregation time", with_settings: { journal_aggregation_time_minutes: 5 } do
    let(:deletion_type) { deletion_cause([1], ["A"]).type }
    let(:other_deletion_type) { other_deletion_cause.type }
    let(:ids_key) { deletion_cause([1], ["A"]).class.ids_key }
    let(:names_key) { deletion_cause([1], ["A"]).class.names_key }

    shared_let(:journable) do
      create(:work_package, journals: { 10.minutes.ago => { user: } })
    end

    def journalize(cause)
      Journals::CreateService.new(journable, user).call(cause:)
    end

    def last_cause
      journable.journals.reload.last.cause
    end

    before do
      journalize(deletion_cause([1], ["A"]))
    end

    it "aggregates them into one journal listing every record" do
      expect { journalize(deletion_cause([2], ["B"])) }
        .not_to change { journable.journals.count }

      expect(last_cause).to eq("type" => deletion_type, ids_key => [1, 2], names_key => %w[A B])
    end

    it "keeps one name per deleted record when records share a name" do
      journalize(deletion_cause([2], ["A"]))

      expect(last_cause).to eq("type" => deletion_type, ids_key => [1, 2], names_key => %w[A A])
    end

    it "does not aggregate an unrelated cause into the deletion journal" do
      expect { journalize(Journal::CausedByWorkPackageParentDeletion.new) }
        .to change { journable.journals.count }.by(1)

      expect(journable.journals.reload[-2].cause)
        .to eq("type" => deletion_type, ids_key => [1], names_key => ["A"])
      expect(last_cause).to eq(Journal::CausedByWorkPackageParentDeletion.new.to_hash)
    end

    it "does not aggregate a deletion of another record type into the deletion journal" do
      expect { journalize(other_deletion_cause) }
        .to change { journable.journals.count }.by(1)

      expect(last_cause["type"]).to eq(other_deletion_type)
    end
  end
end
