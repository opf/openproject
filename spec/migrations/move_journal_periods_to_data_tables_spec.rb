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

RSpec.describe MoveJournalPeriodsToDataTables, type: :model do
  include_context "with journal data on journals"

  subject(:migrate_up) do
    ActiveRecord::Migration.suppress_messages { described_class.new.up }
    reset_journal_column_information
  end

  let(:connection) { ActiveRecord::Base.connection }
  let(:work_package) do
    create(:work_package,
           journals: {
             3.days.ago => { subject: "First" },
             2.days.ago => { subject: "Second" },
             1.day.ago => { subject: "Third" }
           })
  end
  let(:project) { work_package.project }

  let(:journals_before) do
    connection.select_rows(<<~SQL.squish)
      SELECT id, journable_type, journable_id, data_type, data_id, validity_period::text, updated_at::text
      FROM journals
      ORDER BY id
    SQL
  end

  def data_rows(table)
    connection.select_rows(<<~SQL.squish)
      SELECT id, journal_id, journable_id, validity_period::text, updated_at::text
      FROM #{table}
      ORDER BY id
    SQL
  end

  def statistics_exist?
    connection.select_value(<<~SQL.squish)
      SELECT EXISTS (SELECT 1 FROM pg_statistic_ext WHERE stxname = 'work_package_journals_validity_period_stats')
    SQL
  end

  def expected_data_rows(data_type)
    journals_before
      .select { |(_, _, _, type)| type == data_type }
      .map { |(id, _, journable_id, _, data_id, period, updated_at)| [data_id, id, journable_id, period, updated_at] }
      .sort
  end

  before do
    work_package
    project
    move_journal_data_back_to_journals
    journals_before
  end

  it "moves each journal's id, journable, period and update time onto its data row" do
    migrate_up

    expect(data_rows("work_package_journals")).to eq(expected_data_rows("Journal::WorkPackageJournal"))
    expect(data_rows("project_journals")).to eq(expected_data_rows("Journal::ProjectJournal"))
  end

  it "keeps the journaled attributes" do
    subjects_before = Journal::WorkPackageJournal.order(:id).pluck(:subject)

    migrate_up

    expect(Journal::WorkPackageJournal.order(:id).pluck(:subject)).to eq(subjects_before)
    expect(work_package.journals.map { it.data.subject }).to eq(%w[First Second Third])
  end

  it "removes data_id, data_type and validity_period from journals" do
    migrate_up

    expect(connection.column_exists?(:journals, :data_id)).to be(false)
    expect(connection.column_exists?(:journals, :data_type)).to be(false)
    expect(connection.column_exists?(:journals, :validity_period)).to be(false)
  end

  it "adds statistics on the work package journals' period" do
    migrate_up

    expect(statistics_exist?).to be(true)
  end

  it "leaves no trace of the schema the tables were rebuilt in" do
    migrate_up

    expect(connection.schema_exists?(described_class::REBUILD_SCHEMA)).to be(false)
  end

  it "keeps the data tables writable, continuing their id sequence" do
    max_id_before = Journal::WorkPackageJournal.maximum(:id)

    migrate_up

    work_package.reload.update!(subject: "Fourth")

    data = work_package.journals.reload.last.data
    expect(data).to have_attributes(subject: "Fourth", journable_id: work_package.id)
    expect(data.id).to be > max_id_before
  end

  context "with a data row whose journal is gone" do
    let(:orphan_data_id) { journals_before.find { it[3] == "Journal::WorkPackageJournal" }[4] }

    before do
      connection.execute("DELETE FROM journals WHERE data_type = 'Journal::WorkPackageJournal' AND data_id = #{orphan_data_id}")
    end

    it "drops the data row" do
      migrate_up

      expect(Journal::WorkPackageJournal.where(id: orphan_data_id)).not_to exist
      expect(Journal::WorkPackageJournal.count).to eq(2)
    end
  end

  context "with journals of a data type unknown to the migration" do
    before do
      connection.execute("UPDATE journals SET data_type = 'Journal::UnknownJournal' WHERE id = #{journals_before.first[0]}")
    end

    it "refuses to run" do
      expect { migrate_up }.to raise_error(/Journals of unknown data types: Journal::UnknownJournal/)
    end
  end

  describe "#down" do
    it "restores the journal columns as they were" do
      migrate_up
      move_journal_data_back_to_journals

      expect(connection.select_rows(<<~SQL.squish)).to eq(journals_before)
        SELECT id, journable_type, journable_id, data_type, data_id, validity_period::text, updated_at::text
        FROM journals
        ORDER BY id
      SQL
    end

    it "removes the statistics on the work package journals' period" do
      migrate_up
      move_journal_data_back_to_journals

      expect(statistics_exist?).to be(false)
    end
  end
end
