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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.

require "spec_helper"
require Rails.root.join("db/migrate/20261130120000_stop_journaling_work_package_category_id.rb")

RSpec.describe StopJournalingWorkPackageCategoryId, type: :model,
                                                    with_settings: { journal_aggregation_time_minutes: 0 } do
  let(:project) { create(:project) }
  let(:alpha) { create(:category, project:, name: "Alpha") }
  let(:beta) { create(:category, project:, name: "Beta") }
  let(:work_package) { create(:work_package, project:) }
  let(:journal) { work_package.journals.last }

  def snapshot(*category_ids)
    Journal::WorkPackageCategoryJournal.where(journal:).delete_all
    category_ids.each { Journal::WorkPackageCategoryJournal.create!(journal:, category_id: it) }
  end

  def stored_category_id(category_id: nil)
    journal.data.update_column(:category_id, category_id)
    yield if block_given?
    ActiveRecord::Migration.suppress_messages { described_class.new.down }
    journal.data.reload.category_id
  end

  describe "#down" do
    it "fills an empty data row from a single snapshot" do
      snapshot(beta.id)

      expect(stored_category_id).to eq(beta.id)
    end

    it "picks the alphabetically first of several snapshotted categories" do
      zeta = create(:category, project:, name: "Zeta")
      snapshot(zeta.id, beta.id, alpha.id)

      expect(stored_category_id).to eq(alpha.id)
    end

    it "leaves a populated data row untouched" do
      snapshot(alpha.id)

      expect(stored_category_id(category_id: beta.id)).to eq(beta.id)
    end

    it "leaves a journal without a snapshot empty" do
      snapshot

      expect(stored_category_id).to be_nil
    end

    it "prefers an existing category over a deleted one" do
      deleted = create(:category, project:, name: "Aardvark")
      snapshot(deleted.id, beta.id)
      deleted.delete

      expect(stored_category_id).to eq(beta.id)
    end

    it "falls back to the lowest snapshotted id when no snapshotted category exists any more" do
      first = create(:category, project:)
      second = create(:category, project:)
      snapshot(second.id, first.id)
      [first, second].each(&:delete)

      expect(stored_category_id).to eq([first.id, second.id].min)
    end
  end

  describe "#up" do
    it "changes nothing" do
      snapshot(alpha.id)
      journal.data.update_column(:category_id, nil)

      ActiveRecord::Migration.suppress_messages { described_class.new.up }

      expect(journal.data.reload.category_id).to be_nil
    end
  end
end
