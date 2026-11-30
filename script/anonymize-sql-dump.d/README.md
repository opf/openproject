# anonymize-sql-dump data files

`script/anonymize-sql-dump` loads a plain `pg_dump` file into a throwaway PostgreSQL container and writes the result to `tmp.dump.sql`. Both modes delete the settings listed in `secret_settings.txt` and empty the tables and settings listed in `cleanup.sql`. Default mode then replaces most text columns with their MD5 hash. Public mode (`--public-projects-only`) instead keeps only public projects and anonymizes users, and leaves the remaining text readable. The script stops if this directory is not next to it.

Pruning deletes rows whose project, work package or other parent is gone, or sets the reference to NULL. Public mode prunes in repeated passes until nothing changes, for every table with a matching column, whatever its action in the manifest.

## Where to change what

| You | Do |
| --- | --- |
| add a table | Add a line `table action` to `manifest.txt`, in alphabetical order; see "Actions". A spec fails and public mode stops until the table is listed. |
| add a `prune` table | Make sure a prune rule covers it; see "Prune rules". A spec fails if none does. |
| add a polymorphic association | Add a `prune_polymorphic` line to `prune_pass.sql` and each class to `polymorphic_types` in `helpers.sql`. A `*_type` column without such a line is not detected. |
| store a new class name in a `*_type` column that has a `prune_polymorphic` line | Add the class and its table to `polymorphic_types` in `helpers.sql`. Public mode aborts on an unknown class that occurs in the dump. |
| add a column with personal data or free text | For public mode, add an `UPDATE` to `public_projects.sql`; for both modes, to `cleanup.sql`. Default mode hashes `text` and `character varying` columns unless `default_hashing.sql` excludes the table, the column, or a column name containing `type`. Nothing detects the new column automatically. |
| add a column to `users` | Add it to the allow-list in `public_projects.sql`, and an `UPDATE` there if it holds personal data. The allow-list alone only stops public mode from aborting. |
| add a key to journal causes that holds integration data | Add it to `integration_cause_keys` in `public_projects.sql`; public mode removes these keys. |
| add a setting that holds a secret | Add its name to `secret_settings.txt`, one name per line in alphabetical order, without comments or blank lines; both modes delete it. The script checks the format before it starts the database. A spec fails until every setting defined with `secret: true` in `config/constants/settings/definition.rb` is listed. Nothing detects other settings that hold credentials, such as plugin settings; add them by hand. |
| empty a table in both modes | Add a `DELETE` to `cleanup.sql`, guarded with `to_regclass` if the table may be absent, as for `dpa_records`. |
| add a table with free text of public projects | Add it to `CONTENT_TABLES` in the script. Otherwise public mode rejects the dump when the text contains something that looks like an email address. |

**Actions.** `delete`: the data must not leave the instance (secrets, credentials, logs); public mode empties these tables. `prune`: rows belong to a project or work package. `keep`: global configuration. `anonymize`: `users` only. The SQL reads only `delete`; the others document intent, and prune rules reach `keep` tables too: a table with a `project_id` column, and `automations` limited only to private projects, with the rows that point at them.

## Prune rules

`manifest.txt` holds one decision per table, so that no table goes unclassified: public mode refuses a dump with an unlisted table, and only the `delete` actions are carried out. `prune_pass.sql` says how rows follow a removed parent row, either deleted or only losing the reference. A `prune` line names a table, a column and the parent table, and a table appears once per column; the other helpers cover references that do not have that shape. Most tables with a `project_id`, `work_package_id` or `journal_id` column need no line; the exceptions are listed below.

A `prune` table is covered when one of these applies. Covered means a rule exists for the table, not that every row goes: polymorphic rows that point at a kept table such as `users` stay.

- It has a `journal_id` column.
- It is a `*_journals` data table without `journal_id`. Its rows stay while a journal points at them; when no journal class name maps to the table name, the table is emptied.
- It has a `project_id` or `work_package_id` column and is not a `*_journals` table or listed in `skip` or `nullify_in` in `prune_pass.sql`. Rows with NULL in the column stay.
- It is named first in a `prune`, `prune_unlinked` or `prune_polymorphic` call in `prune_pass.sql`, and the parent table is itself pruned. `prune` with a fourth argument `true` only sets the column to NULL.
- It is `labels`, pruned by `prune_unreferenced_labels`.

## Check your change

- `spec/scripts/anonymize_sql_dump_spec.rb` runs with the regular test suite. It checks that every table of the test database is in the manifest, that every `prune` table has a rule that removes its rows, that every foreign key from a table that is not emptied, pointing at a table public mode removes rows from, has a rule in `prune_pass.sql` (it does not check references without a foreign key, or self references), that every setting defined with `secret: true` is in `secret_settings.txt`, and that the script's start-up checks accept the data files and reject broken ones.
- `script/anonymize-sql-dump-check [--mode public|default|all] [--expect-failure 'MODE: ASSERTION']... dump.sql` runs the script in Docker containers and checks which marker rows survive. It needs a complete plain `pg_dump` of a migrated and seeded database, as the workflow `.github/workflows/anonymize-sql-dump-check.yml` produces. Use it only for dumps without customer data: it skips the bastion check and prints rows. Exit status 1 means an assertion failed, 2 a setup problem. `--expect-failure` marks a known failing assertion as XFAIL; the check fails when it passes or does not run. The marker rows in `script/anonymize-sql-dump-check.d/canaries.sql` cover a fixed set of tables, so a new table is exercised only if you add a marker row there.

## Known limits

- `cleanup.sql`, and in default mode the hashing in `default_hashing.sql`, run without stopping on SQL errors.
- Default mode does not hash `jsonb` or array columns.
- Neither mode hashes `settings`; a setting that is not listed in `secret_settings.txt` or `cleanup.sql` stays readable.
- Default mode fails the check ([OP-20907](https://community.openproject.org/wp/OP-20907)): hashing `project_phases.status` violates the check constraint `project_phases_status_valid`, and the error rolls back the whole hashing block. The workflow expects exactly the three default-mode failures this causes (the error after the import and both `CANARY_HASHED_LABEL` assertions) and fails on any other result.
