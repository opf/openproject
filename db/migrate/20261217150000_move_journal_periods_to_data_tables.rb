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

# Data rows reference their journal and carry its period instead of the journal pointing to them.
# Module-owned data tables are included so that dropping journals.data_type/data_id does not depend
# on the order of migrations across modules.
# https://community.openproject.org/wp/PERF-14
class MoveJournalPeriodsToDataTables < ActiveRecord::Migration[8.1]
  DATA_TABLES = {
    "Journal::AttachmentJournal" => "attachment_journals",
    "Journal::BudgetJournal" => "budget_journals",
    "Journal::ChangesetJournal" => "changeset_journals",
    "Journal::DocumentJournal" => "document_journals",
    "Journal::MeetingJournal" => "meeting_journals",
    "Journal::MessageJournal" => "message_journals",
    "Journal::NewsJournal" => "news_journals",
    "Journal::ProjectJournal" => "project_journals",
    "Journal::ResourceAllocationJournal" => "resource_allocation_journals",
    "Journal::TimeEntryJournal" => "time_entry_journals",
    "Journal::WikiPageJournal" => "wiki_page_journals",
    "Journal::WorkPackageJournal" => "work_package_journals"
  }.freeze

  # Besides the primary key.
  INDEXES = {
    "news_journals" => [
      [:project_id]
    ],
    "resource_allocation_journals" => [
      [%i[entity_type entity_id], { name: "index_resource_allocation_journals_on_entity" }],
      [:principal_id],
      [:requested_by_id],
      [:reviewed_by_id]
    ],
    "time_entry_journals" => [
      [%i[entity_type entity_id], { name: "index_time_entry_journals_on_entity" }],
      [:logged_by_id],
      [:project_id]
    ],
    "work_package_journals" => [
      [:assigned_to_id],
      [:author_id],
      [:backlog_bucket_id],
      [:category_id],
      [:due_date],
      [:parent_id],
      [:project_id],
      [:reporter_id, { where: "reporter_id IS NOT NULL" }],
      [:responsible_id],
      [:schedule_manually],
      [:sprint_id],
      [:start_date],
      [:status_id],
      [:type_id],
      [:version_id],
      [%i[sprint_id status_id project_id type_id], { name: "work_package_journal_on_burndown_attributes" }]
    ]
  }.freeze

  FOREIGN_KEYS = {
    "resource_allocation_journals" => [
      [:users, { column: :principal_id }],
      [:users, { column: :requested_by_id }],
      [:users, { column: :reviewed_by_id }]
    ],
    "time_entry_journals" => [
      [:users, { column: :logged_by_id }]
    ],
    "work_package_journals" => [
      [:backlog_buckets, { column: :backlog_bucket_id, on_delete: :nullify }],
      [:sprints, { column: :sprint_id, on_delete: :nullify }]
    ]
  }.freeze

  # The new table is built under the old name in a schema of its own, so that the constraint names
  # PostgreSQL generates for it equal those of a freshly created table.
  REBUILD_SCHEMA = "journal_data_rebuild"

  def up
    execute "LOCK TABLE journals IN EXCLUSIVE MODE"
    ensure_all_data_types_known

    execute "CREATE SCHEMA #{REBUILD_SCHEMA}"
    DATA_TABLES.each { |data_type, table| rebuild_with_journal_columns(data_type, table) }
    execute "DROP SCHEMA #{REBUILD_SCHEMA}"

    add_index :work_package_journals,
              "project_id, journable_id, lower(validity_period)",
              include: %i[status_id validity_period],
              name: "index_work_package_journals_on_timeline"

    # Without it, the planner guesses the selectivity of the historic timestamp condition
    # (lower/upper/upper_inf of the period) and overestimates the matching rows severalfold.
    execute <<~SQL.squish
      CREATE STATISTICS work_package_journals_validity_period_stats
      ON (lower(validity_period)), (upper(validity_period)), (upper_inf(validity_period))
      FROM work_package_journals
    SQL
    execute "ANALYZE work_package_journals"

    remove_columns :journals, :validity_period, :data_id, :data_type
  end

  def down
    change_table :journals, bulk: true do |t|
      t.string :data_type
      t.bigint :data_id
      t.tstzrange :validity_period
    end

    DATA_TABLES.each do |data_type, table|
      execute <<~SQL.squish
        UPDATE journals
        SET data_type = #{quote(data_type)}, data_id = data.id, validity_period = data.validity_period
        FROM #{table} data
        WHERE data.journal_id = journals.id
      SQL

      remove_columns table, :journal_id, :journable_id, :validity_period, :updated_at
    end

    restore_journal_constraints
  end

  private

  # A journal type unknown here would lose its data when journals.data_type is dropped.
  def ensure_all_data_types_known
    unknown = select_values("SELECT DISTINCT data_type FROM journals") - DATA_TABLES.keys
    raise "Journals of unknown data types: #{unknown.join(', ')}" if unknown.any?
  end

  # Rebuilt rather than updated in place: an UPDATE writes every row anew in the order of the
  # journals table, scattering the data rows and bloating table and indexes to twice their size.
  # Data rows without a journal are left out.
  def rebuild_with_journal_columns(data_type, table)
    execute "LOCK TABLE #{table} IN EXCLUSIVE MODE"

    copy_with_journal_columns(data_type, table)

    execute "ALTER SEQUENCE #{table}_id_seq OWNED BY NONE"
    execute "DROP TABLE #{table}"
    execute "ALTER TABLE #{REBUILD_SCHEMA}.#{table} SET SCHEMA #{quote_table_name(current_schema)}"
    execute "ALTER SEQUENCE #{table}_id_seq OWNED BY #{table}.id"

    restore_table_constraints(table)
    add_journal_constraints(table)

    execute "ANALYZE #{table}"
  end

  def restore_table_constraints(table)
    execute "ALTER TABLE #{table} ADD PRIMARY KEY (id)"
    INDEXES.fetch(table, []).each { |(columns, options)| add_index table, columns, **options.to_h }
    FOREIGN_KEYS.fetch(table, []).each { |(to_table, options)| add_foreign_key table, to_table, **options }
  end

  def copy_with_journal_columns(data_type, table)
    execute "CREATE TABLE #{REBUILD_SCHEMA}.#{table} (LIKE #{table} INCLUDING ALL EXCLUDING INDEXES)"
    execute <<~SQL.squish
      ALTER TABLE #{REBUILD_SCHEMA}.#{table}
      ADD COLUMN journal_id bigint NOT NULL,
      ADD COLUMN journable_id bigint NOT NULL,
      ADD COLUMN validity_period tstzrange NOT NULL,
      ADD COLUMN updated_at timestamp with time zone NOT NULL
    SQL
    execute <<~SQL.squish
      INSERT INTO #{REBUILD_SCHEMA}.#{table}
      SELECT data.*, journals.id, journals.journable_id, journals.validity_period, journals.updated_at
      FROM #{table} data
      JOIN journals ON journals.data_type = #{quote(data_type)} AND journals.data_id = data.id
      ORDER BY data.id
    SQL
  end

  def add_journal_constraints(table)
    add_index table, :journal_id, unique: true
    add_foreign_key table, :journals, on_delete: :cascade
    add_check_constraint table, "NOT isempty(validity_period)", name: "#{table}_validity_period_not_empty"
    execute <<~SQL.squish
      ALTER TABLE #{table}
      ADD CONSTRAINT non_overlapping_#{table}_validity_periods
      EXCLUDE USING gist (journable_id WITH =, validity_period WITH &&) DEFERRABLE
    SQL
  end

  def restore_journal_constraints
    change_column_null :journals, :data_type, false
    change_column_null :journals, :data_id, false
    add_index :journals, %i[data_id data_type], unique: true
    add_check_constraint :journals,
                         "NOT isempty(validity_period) AND validity_period IS NOT NULL",
                         name: "journals_validity_period_not_empty"
    execute <<~SQL.squish
      ALTER TABLE journals
      ADD CONSTRAINT non_overlapping_journals_validity_periods
      EXCLUDE USING gist (journable_id WITH =, journable_type WITH =, validity_period WITH &&) DEFERRABLE
    SQL
  end
end
