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

class DeleteJournalsWithoutData < ActiveRecord::Migration[8.1]
  # The foreign keys of notifications (cascade) and itsm_email_messages (nullify) take care of
  # those two tables.
  REFERENCING_TABLES = %w[
    attachable_journals
    bcf_comments
    custom_comment_journals
    customizable_journals
    label_journals
    meeting_agenda_item_journals
    meeting_outcome_journals
    meeting_participant_journals
    meeting_section_journals
    project_phase_journals
    storages_file_links_journals
    work_package_category_journals
    work_package_version_journals
  ].freeze

  def up
    execute <<~SQL.squish
      CREATE TEMPORARY TABLE broken_journals (
        id bigint PRIMARY KEY,
        journable_type character varying,
        journable_id bigint,
        version integer,
        validity_period tstzrange
      ) ON COMMIT DROP
    SQL

    select_values("SELECT DISTINCT data_type FROM journals").each do |data_type|
      execute insert_broken_journals_sql(data_type)
    end

    REFERENCING_TABLES.each do |table|
      execute "DELETE FROM #{table} WHERE journal_id IN (SELECT id FROM broken_journals)"
    end

    execute <<~SQL.squish
      DELETE FROM emoji_reactions
      WHERE reactable_type = 'Journal' AND reactable_id IN (SELECT id FROM broken_journals)
    SQL

    # Attachments without a container are removed, files included, by Attachments::CleanupUncontaineredJob.
    execute <<~SQL.squish
      UPDATE attachments SET container_type = NULL, container_id = NULL
      WHERE container_type = 'Journal' AND container_id IN (SELECT id FROM broken_journals)
    SQL

    execute "DELETE FROM journals WHERE id IN (SELECT id FROM broken_journals)"

    execute close_validity_period_gaps_sql
  end

  def down
    # Broken journals cannot be restored.
  end

  private

  # The data table of a journal type may be gone altogether (e.g. meeting_content_journals),
  # in which case every journal of that type is broken.
  def insert_broken_journals_sql(data_type)
    data_table = data_type.demodulize.underscore.pluralize

    missing_data = if table_exists?(data_table)
                     "AND NOT EXISTS (SELECT 1 FROM #{data_table} data WHERE data.id = journals.data_id)"
                   end

    <<~SQL.squish
      INSERT INTO broken_journals
      SELECT id, journable_type, journable_id, version, validity_period FROM journals
      WHERE data_type = #{quote(data_type)}
      #{missing_data}
    SQL
  end

  # For journables that still have journals, the remaining journals take over the periods of the
  # deleted ones: a journal extends to the start of the next remaining one (or, if none follows,
  # to the end of the last deleted one, which may be open), and the first remaining journal starts
  # where the first deleted one before it started. Otherwise the journable would not exist in
  # between for historic reads.
  def close_validity_period_gaps_sql
    <<~SQL.squish
      WITH remaining AS (
        SELECT journals.id,
               journals.validity_period,
               lead(lower(journals.validity_period)) OVER journable_versions AS next_lower,
               row_number() OVER journable_versions AS position,
               (SELECT min(lower(broken.validity_period))
                FROM broken_journals broken
                WHERE broken.journable_type = journals.journable_type
                AND broken.journable_id = journals.journable_id
                AND broken.version < journals.version) AS broken_before_lower,
               (SELECT broken.validity_period
                FROM broken_journals broken
                WHERE broken.journable_type = journals.journable_type
                AND broken.journable_id = journals.journable_id
                AND broken.version > journals.version
                ORDER BY broken.version DESC
                LIMIT 1) AS broken_after_period
        FROM journals
        WHERE (journals.journable_type, journals.journable_id) IN (SELECT journable_type, journable_id FROM broken_journals)
        WINDOW journable_versions AS (PARTITION BY journals.journable_type, journals.journable_id ORDER BY journals.version)
      ),
      closed AS (
        SELECT id,
               validity_period,
               tstzrange(
                 CASE WHEN position = 1 AND broken_before_lower IS NOT NULL
                   THEN broken_before_lower
                   ELSE lower(validity_period)
                 END,
                 CASE
                   WHEN next_lower IS NOT NULL THEN next_lower
                   WHEN broken_after_period IS NOT NULL THEN upper(broken_after_period)
                   ELSE upper(validity_period)
                 END,
                 '[)'
               ) AS closed_period
        FROM remaining
      )
      UPDATE journals
      SET validity_period = closed.closed_period
      FROM closed
      WHERE journals.id = closed.id
      AND closed.validity_period <> closed.closed_period
    SQL
  end
end
