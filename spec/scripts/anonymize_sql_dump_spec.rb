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
require "open3"

RSpec.describe "script/anonymize-sql-dump", :aggregate_failures do # rubocop:disable RSpec/DescribeClass
  let(:script_dir) { File.expand_path("../../script", __dir__) }
  let(:manifest) { File.join(script_dir, "anonymize-sql-dump.d/manifest.txt") }
  let(:manifest_entries) { File.readlines(manifest, chomp: true).map(&:split) }
  let(:manifest_names) { manifest_entries.map(&:first) }

  def indented(names)
    names.map { "  #{it}" }.join("\n")
  end

  def unclassified_message(tables)
    <<~MESSAGE
      No action for these tables in script/anonymize-sql-dump.d/manifest.txt:
      #{indented(tables)}

      Add one line per table, in alphabetical order, for example:
        #{tables.first} prune

      Choose the action:
        prune   rows belong to a project or work package   (like: meetings prune)
        keep    global configuration                       (like: statuses keep)
        delete  must not leave the instance: tokens,       (like: oauth_access_tokens delete)
                credentials, logs

      prune needs a project_id, work_package_id or journal_id column, or a rule
      in script/anonymize-sql-dump.d/prune_pass.sql. Details: script/anonymize-sql-dump.d/README.md

      Not your table? A migration from another branch left it in your test database. Rebuild the test
      database from this branch's schema (docs/development/testing/running-tests-locally/README.md):
        RAILS_ENV=development rails db:migrate db:test:prepare
    MESSAGE
  end

  def unlisted_message(names)
    <<~MESSAGE
      These settings are defined with secret: true but are not in script/anonymize-sql-dump.d/secret_settings.txt.
      Both modes delete the listed settings from dumps handed to developers.

      Add these lines to script/anonymize-sql-dump.d/secret_settings.txt, in alphabetical order:
      #{indented(names)}
    MESSAGE
  end

  it "classifies every database table" do
    unclassified = ActiveRecord::Base.connection.tables - manifest_names

    expect(unclassified).to be_empty, unclassified_message(unclassified.sort)
  end

  it "lists every secret setting" do
    listed = File.readlines(File.join(script_dir, "anonymize-sql-dump.d/secret_settings.txt"), chomp: true)
    unlisted = Settings::Definition.all.values.select(&:secret?).map(&:name) - listed

    expect(unlisted).to be_empty, unlisted_message(unlisted.sort)
  end

  describe "start-up checks" do
    attr_reader :tmpdir

    around do |example|
      FileUtils.mkdir_p(Rails.root.join("tmp"))
      Dir.mktmpdir("anonymize-sql-dump", Rails.root.join("tmp").to_s) do |dir|
        @tmpdir = dir
        example.run
      end
    end

    let(:script_copy) { File.join(tmpdir, "anonymize-sql-dump") }
    let(:data_dir_copy) { File.join(tmpdir, "anonymize-sql-dump.d") }
    let(:manifest_copy) { File.join(data_dir_copy, "manifest.txt") }
    let(:dump_file) { File.join(tmpdir, "dump.sql") }
    let(:stub_bin) { File.join(tmpdir, "bin") }

    before do
      FileUtils.cp(File.join(script_dir, "anonymize-sql-dump"), script_copy)
      FileUtils.cp_r(File.join(script_dir, "anonymize-sql-dump.d"), data_dir_copy)
      FileUtils.touch(dump_file)

      FileUtils.mkdir_p(stub_bin)
      File.write(File.join(stub_bin, "docker"), "#!/bin/sh\nexit 99\n", perm: 0o755)
    end

    def run_script(*)
      env = { "PATH" => "#{stub_bin}:/usr/bin:/bin" }
      Open3.capture2e(env, script_copy, "--skip-bastion-check", *, unsetenv_others: true)
    end

    def append_to_manifest(line)
      File.open(manifest_copy, "a") { it.puts(line) }
    end

    it "accepts the checked-in manifest and reaches the first docker call" do
      output, status = run_script(dump_file)

      expect(output).not_to include("Error:")
      expect(output).to include("STARTING DATABASE CONTAINER")
      expect(status.exitstatus).to eq(99)
    end

    it "rejects a line that is not in the format \"table action\"" do
      append_to_manifest("not a valid line")

      output, status = run_script(dump_file)

      expect(output).to include("manifest.txt:#{File.readlines(manifest_copy).size}: expected \"table action\"")
      expect(status.exitstatus).to eq(1)
    end

    it "rejects a table that is listed twice" do
      append_to_manifest(File.readlines(manifest).first)

      output, status = run_script(dump_file)

      expect(output).to include("is listed more than once")
      expect(status.exitstatus).to eq(1)
    end

    it "rejects an empty list of secret settings" do
      File.write(File.join(data_dir_copy, "secret_settings.txt"), "")

      output, status = run_script(dump_file)

      expect(output).to include("lists no settings")
      expect(status.exitstatus).to eq(1)
    end

    it "rejects a data directory with a missing file" do
      FileUtils.rm(File.join(data_dir_copy, "helpers.sql"))

      output, status = run_script(dump_file)

      expect(output).to include("helpers.sql is missing")
      expect(status.exitstatus).to eq(1)
    end
  end

  describe "prune rules" do
    let(:connection) { ActiveRecord::Base.connection }
    let(:data_dir) { File.join(script_dir, "anonymize-sql-dump.d") }
    let(:pruned_names) { manifest_entries.filter_map { |name, action| name if action == "prune" } }

    # The recorders repeat the existence checks of the helpers in helpers.sql; a change to those checks
    # has to be repeated here.
    let(:recorders) { <<~SQL.squish }
      CREATE TEMP TABLE prune_calls (tbl text, col text, parent text, nullify boolean, direct boolean);
      CREATE TEMP TABLE safe_references (tbl text, col text, parent text);

      CREATE OR REPLACE FUNCTION pg_temp.prune(tbl text, col text, parent text, nullify boolean DEFAULT false)
      RETURNS bigint LANGUAGE sql AS $$
        INSERT INTO prune_calls SELECT tbl, col, parent, nullify, false
        WHERE pg_temp.column_exists(tbl, col) AND pg_temp.table_exists(parent);
        INSERT INTO safe_references SELECT tbl, col, parent
        WHERE pg_temp.column_exists(tbl, col) AND pg_temp.table_exists(parent);
        SELECT 0::bigint
      $$;

      CREATE OR REPLACE FUNCTION pg_temp.prune_unlinked(tbl text, link_table text, link_col text, protect text DEFAULT 'false')
      RETURNS bigint LANGUAGE sql AS $$
        INSERT INTO prune_calls SELECT tbl, NULL, link_table, false, true
        WHERE pg_temp.table_exists(tbl) AND pg_temp.column_exists(link_table, link_col);
        INSERT INTO safe_references SELECT link_table, link_col, tbl
        WHERE pg_temp.table_exists(tbl) AND pg_temp.column_exists(link_table, link_col);
        SELECT 0::bigint
      $$;

      CREATE OR REPLACE FUNCTION pg_temp.prune_polymorphic(tbl text, assoc text)
      RETURNS bigint LANGUAGE sql AS $$
        INSERT INTO prune_calls SELECT tbl, NULL, NULL, false, true
        WHERE pg_temp.column_exists(tbl, assoc || '_type');
        SELECT 0::bigint
      $$;

      CREATE OR REPLACE FUNCTION pg_temp.prune_unreferenced_labels() RETURNS bigint LANGUAGE sql AS $$
        INSERT INTO prune_calls SELECT 'labels', NULL, NULL, false, true
        WHERE pg_temp.table_exists('labels') AND pg_temp.table_exists('labelings');
        INSERT INTO safe_references SELECT 'labelings', 'label_id', 'labels'
        WHERE pg_temp.table_exists('labels') AND pg_temp.table_exists('labelings');
        SELECT 0::bigint
      $$;

      CREATE OR REPLACE FUNCTION pg_temp.prune_journal_data() RETURNS bigint LANGUAGE sql AS $$
        INSERT INTO prune_calls
          SELECT t.table_name::text, NULL, NULL, false, true FROM information_schema.tables t
          WHERE t.table_schema = 'public' AND t.table_type = 'BASE TABLE' AND t.table_name::text LIKE '%\\_journals'
            AND NOT pg_temp.column_exists(t.table_name::text, 'journal_id');
        SELECT 0::bigint
      $$;
    SQL

    def recorded_prune_rules
      helpers, pass = %w[helpers.sql prune_pass.sql].map { File.read(File.join(data_dir, it)) }
      rules = nil
      connection.transaction(requires_new: true) do
        [helpers, recorders, pass].each { connection.execute(it) }
        connection.execute("SELECT pg_temp.prune_pass()")
        rules = {
          calls: connection.select_rows("SELECT tbl, col, parent, nullify, direct FROM prune_calls"),
          references: connection.select_rows("SELECT tbl, col, parent FROM safe_references"),
          required_clears: connection.select_rows(<<~SQL.squish)
            SELECT p.tbl, p.col FROM prune_calls p
            JOIN pg_class c ON c.relname = p.tbl AND c.relnamespace = 'public'::regnamespace
            JOIN pg_attribute a ON a.attrelid = c.oid AND a.attname = p.col
            WHERE p.nullify AND a.attnotnull
          SQL
        }
        raise ActiveRecord::Rollback
      end
      rules
    end

    def removal_edges(calls)
      calls.reject { |_, _, _, nullify, _| nullify }.map { |table, _, parent, _, _| [table, parent] }
    end

    def foreign_keys
      connection.select_rows(<<~SQL.squish).map { |table, parent, pairs| [table, parent, pairs.split(",").map { it.split(":") }] }
        SELECT r.relname, f.relname, string_agg(a.attname || ':' || fa.attname, ',' ORDER BY k.position)
        FROM pg_constraint c
        JOIN pg_class r ON r.oid = c.conrelid
        JOIN pg_class f ON f.oid = c.confrelid
        CROSS JOIN LATERAL unnest(c.conkey, c.confkey) WITH ORDINALITY AS k(col, ref, position)
        JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.col
        JOIN pg_attribute fa ON fa.attrelid = c.confrelid AND fa.attnum = k.ref
        WHERE c.contype = 'f' AND c.connamespace = 'public'::regnamespace AND c.conrelid <> c.confrelid
        GROUP BY c.oid, r.relname, f.relname
      SQL
    end

    def covered_tables(edges)
      covered = %w[projects work_packages]
      loop do
        reached = edges.select { |_, parent| parent.nil? || covered.include?(parent) }.map(&:first)
        break if (reached - covered).empty?

        covered |= reached
      end
      covered
    end

    def uncovered_message(tables)
      <<~MESSAGE
        Public mode leaves rows of private projects in these tables, classified prune in manifest.txt:
        #{indented(tables)}

        Either add one rule per table to script/anonymize-sql-dump.d/prune_pass.sql, for example:
          total := total + pg_temp.prune('#{tables.first}', '<parent>_id', '<parents>');
        like this existing one:
          total := total + pg_temp.prune('meeting_sections', 'meeting_id', 'meetings');
        A rule whose fourth argument is true only clears the column and does not count.
        Other rules: prune_polymorphic for a *_type and *_id column pair, prune_unlinked for rows
        that stay alive through a link table.

        Or change the table in script/anonymize-sql-dump.d/manifest.txt, for example:
          #{tables.first} keep
        (keep for global configuration, delete for data that must not leave the instance).

        Details: script/anonymize-sql-dump.d/README.md
      MESSAGE
    end

    def unhandled_references_message(references)
      lines = references.flat_map { |table, parent, columns| columns.map { "  #{table}.#{it} references #{parent}" } }
      table, parent, columns = references.first
      examples = columns.to_a.flat_map do |column|
        ["  total := total + pg_temp.prune('#{table}', '#{column}', '#{parent}');          (delete the rows)",
         "  total := total + pg_temp.prune('#{table}', '#{column}', '#{parent}', true);    (only clear the column)"]
      end
      <<~MESSAGE
        Public mode can remove the rows these columns point at, and no rule handles the rows that point at them:
        #{lines.join("\n")}

        The script fails when it restores the foreign keys. Add one rule per reference to
        script/anonymize-sql-dump.d/prune_pass.sql, for example:
        #{examples.join("\n")}

        Details: script/anonymize-sql-dump.d/README.md
      MESSAGE
    end

    it "follows every pruned table with a prune rule" do
      covered = covered_tables(removal_edges(recorded_prune_rules[:calls]))
      uncovered = (pruned_names & connection.tables) - covered

      expect(uncovered).to be_empty, uncovered_message(uncovered.sort)
    end

    it "gives every reference to a table that loses rows a prune rule" do
      rules = recorded_prune_rules
      lost = covered_tables(removal_edges(rules[:calls])) +
        rules[:calls].filter_map { |table, _, _, nullify, direct| table if direct && !nullify } +
        manifest_entries.filter_map { |name, action| name if action == "delete" }
      actions = manifest_entries.to_h
      handled = rules[:references].to_set

      unhandled = foreign_keys.filter_map do |table, parent, pairs|
        next unless lost.include?(parent) && actions[table] && actions[table] != "delete"
        next if pairs.any? { |column, referenced| referenced == "id" && handled.include?([table, column, parent]) }

        [table, parent, pairs.map(&:first)]
      end

      expect(unhandled).to be_empty, unhandled_references_message(unhandled.sort)
    end

    it "only clears columns that accept NULL" do
      required = recorded_prune_rules[:required_clears]

      expect(required).to be_empty, "prune_pass.sql clears columns that are NOT NULL: #{required.map { it.join('.') }.join(', ')}"
    end
  end
end
