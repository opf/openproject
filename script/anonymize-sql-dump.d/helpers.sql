SET client_min_messages TO NOTICE;

CREATE FUNCTION pg_temp.table_exists(tbl text) RETURNS boolean LANGUAGE sql AS $$
  SELECT to_regclass(format('public.%I', tbl)) IS NOT NULL
$$;

CREATE FUNCTION pg_temp.column_exists(tbl text, col text) RETURNS boolean LANGUAGE sql AS $$
  SELECT EXISTS (SELECT FROM information_schema.columns
                 WHERE table_schema = 'public' AND table_name = tbl AND column_name = col)
$$;

CREATE FUNCTION pg_temp.report(affected bigint, message text) RETURNS bigint LANGUAGE plpgsql AS $$
BEGIN
  IF affected > 0 THEN
    RAISE NOTICE '%: %', message, affected;
  END IF;
  RETURN affected;
END $$;

CREATE FUNCTION pg_temp.delete_all(tbl text) RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE affected bigint;
BEGIN
  IF NOT pg_temp.table_exists(tbl) THEN
    RETURN 0;
  END IF;
  EXECUTE format('DELETE FROM %I', tbl);
  GET DIAGNOSTICS affected = ROW_COUNT;
  RETURN pg_temp.report(affected, format('Deleted all of %s', tbl));
END $$;

CREATE FUNCTION pg_temp.prune(tbl text, col text, parent text, nullify boolean DEFAULT false) RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE affected bigint;
BEGIN
  IF NOT pg_temp.column_exists(tbl, col) OR NOT pg_temp.table_exists(parent) THEN
    RETURN 0;
  END IF;
  IF nullify THEN
    EXECUTE format('UPDATE %1$I c SET %2$I = NULL WHERE c.%2$I IS NOT NULL AND NOT EXISTS (SELECT FROM %3$I p WHERE p.id = c.%2$I)', tbl, col, parent);
  ELSE
    EXECUTE format('DELETE FROM %1$I c WHERE c.%2$I IS NOT NULL AND NOT EXISTS (SELECT FROM %3$I p WHERE p.id = c.%2$I)', tbl, col, parent);
  END IF;
  GET DIAGNOSTICS affected = ROW_COUNT;
  RETURN pg_temp.report(affected, format('%s %s.%s without %s', CASE WHEN nullify THEN 'Unlinked' ELSE 'Deleted' END, tbl, col, parent));
END $$;

CREATE FUNCTION pg_temp.prune_everywhere(col text, parent text, nullify_in text[] DEFAULT '{}', skip text[] DEFAULT '{}',
                                         with_journal_tables boolean DEFAULT false) RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE tbl text; total bigint := 0;
BEGIN
  FOR tbl IN
    SELECT c.table_name::text FROM information_schema.columns c
    JOIN information_schema.tables t ON t.table_schema = c.table_schema AND t.table_name = c.table_name
    WHERE c.table_schema = 'public' AND t.table_type = 'BASE TABLE' AND c.column_name = col
      AND c.table_name::text <> ALL (skip)
      AND (with_journal_tables OR c.table_name::text NOT LIKE '%\_journals')
    ORDER BY 1
  LOOP
    total := total + pg_temp.prune(tbl, col, parent, tbl = ANY (nullify_in));
  END LOOP;
  RETURN total;
END $$;

CREATE FUNCTION pg_temp.prune_unlinked(tbl text, link_table text, link_col text, protect text DEFAULT 'false') RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE affected bigint;
BEGIN
  IF NOT pg_temp.table_exists(tbl) OR NOT pg_temp.column_exists(link_table, link_col) THEN
    RETURN 0;
  END IF;
  EXECUTE format('DELETE FROM %1$I r WHERE NOT (%4$s) AND NOT EXISTS (SELECT FROM %2$I l WHERE l.%3$I = r.id)',
                 tbl, link_table, link_col, protect);
  GET DIAGNOSTICS affected = ROW_COUNT;
  RETURN pg_temp.report(affected, format('Deleted %s without %s', tbl, link_table));
END $$;

CREATE FUNCTION pg_temp.prune_unreferenced_labels() RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE affected bigint; sql text := 'DELETE FROM labels l WHERE NOT EXISTS (SELECT FROM labelings WHERE label_id = l.id)';
BEGIN
  IF NOT pg_temp.table_exists('labels') OR NOT pg_temp.table_exists('labelings') THEN
    RETURN 0;
  END IF;
  IF pg_temp.table_exists('label_journals') THEN
    sql := sql || ' AND NOT EXISTS (SELECT FROM label_journals WHERE label_id = l.id)';
  END IF;
  EXECUTE sql;
  GET DIAGNOSTICS affected = ROW_COUNT;
  RETURN pg_temp.report(affected, 'Deleted labels without labelings or label journals');
END $$;

CREATE TEMP TABLE polymorphic_types (type text PRIMARY KEY, table_name text NOT NULL);
INSERT INTO polymorphic_types VALUES
  ('Attachment', 'attachments'),
  ('AttributeHelpText', 'attribute_help_texts'),
  ('Bim::Bcf::Issue', 'bcf_issues'),
  ('Bim::Bcf::Viewpoint', 'bcf_viewpoints'),
  ('Bim::IfcModels::IfcModel', 'ifc_models'),
  ('Boards::Grid', 'grids'),
  ('Budget', 'budgets'),
  ('Changeset', 'changesets'),
  ('Comment', 'comments'),
  ('CostEntry', 'cost_entries'),
  ('CostObject', 'cost_objects'),
  ('Document', 'documents'),
  ('Export', 'exports'),
  ('Backup', 'exports'),
  ('CostQuery::Export', 'exports'),
  ('MeetingExport', 'exports'),
  ('Projects::Export', 'exports'),
  ('WorkPackages::Export', 'exports'),
  ('Forum', 'forums'),
  ('Grids::Grid', 'grids'),
  ('Grids::MyPage', 'grids'),
  ('Grids::Overview', 'grids'),
  ('Group', 'users'),
  ('Journal', 'journals'),
  ('Meeting', 'meetings'),
  ('MeetingAgendaItem', 'meeting_agenda_items'),
  ('MeetingContent', 'meeting_contents'),
  ('Message', 'messages'),
  ('MyProjectsOverview', 'my_projects_overviews'),
  ('News', 'news'),
  ('Notification', 'notifications'),
  ('PersistedQuery', 'persisted_queries'),
  ('PersistedView', 'persisted_views'),
  ('PlaceholderUser', 'users'),
  ('Principal', 'users'),
  ('Project', 'projects'),
  ('Project::Phase', 'project_phases'),
  ('ProjectQuery', 'project_queries'),
  ('Query', 'queries'),
  ('RecurringMeeting', 'recurring_meetings'),
  ('Reminder', 'reminders'),
  ('ResourceAllocation', 'resource_allocations'),
  ('Sprint', 'sprints'),
  ('Agile::Sprint', 'sprints'),
  ('TimeEntry', 'time_entries'),
  ('User', 'users'),
  ('Version', 'versions'),
  ('Wiki', 'wikis'),
  ('WikiContent', 'wiki_contents'),
  ('WikiPage', 'wiki_pages'),
  ('WorkPackage', 'work_packages');

CREATE FUNCTION pg_temp.prune_polymorphic(tbl text, assoc text) RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE type_col text := assoc || '_type'; id_col text := assoc || '_id'; record_type text; target text; affected bigint; total bigint := 0;
BEGIN
  IF NOT pg_temp.column_exists(tbl, type_col) THEN
    RETURN 0;
  END IF;
  FOR record_type IN EXECUTE format('SELECT DISTINCT %1$I FROM %2$I WHERE %1$I IS NOT NULL', type_col, tbl) LOOP
    SELECT pt.table_name INTO target FROM polymorphic_types pt WHERE pt.type = record_type;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Unknown type % in %.%. Add it to polymorphic_types in script/anonymize-sql-dump.d/helpers.sql.', record_type, tbl, type_col;
    END IF;
    IF pg_temp.table_exists(target) THEN
      EXECUTE format('DELETE FROM %1$I c WHERE c.%2$I = %3$L AND NOT EXISTS (SELECT FROM %4$I p WHERE p.id = c.%5$I)',
                     tbl, type_col, record_type, target, id_col);
    ELSE
      EXECUTE format('DELETE FROM %1$I WHERE %2$I = %3$L', tbl, type_col, record_type);
    END IF;
    GET DIAGNOSTICS affected = ROW_COUNT;
    total := total + pg_temp.report(affected, format('Deleted %s.%s of %s without record', tbl, assoc, record_type));
  END LOOP;
  RETURN total;
END $$;

CREATE FUNCTION pg_temp.prune_journal_data() RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE tbl text; data_types text[]; affected bigint; total bigint := 0;
BEGIN
  FOR tbl IN
    SELECT t.table_name::text FROM information_schema.tables t
    WHERE t.table_schema = 'public' AND t.table_type = 'BASE TABLE'
      AND t.table_name::text LIKE '%\_journals'
      AND NOT pg_temp.column_exists(t.table_name::text, 'journal_id')
    ORDER BY 1
  LOOP
    SELECT coalesce(array_agg(DISTINCT j.data_type), '{}') INTO data_types FROM journals j
    WHERE lower(regexp_replace(regexp_replace(j.data_type, '^Journal::', ''), '([a-z0-9])([A-Z])', '\1_\2', 'g')) || 's' = tbl;
    EXECUTE format('DELETE FROM %1$I d WHERE NOT EXISTS (SELECT FROM journals j WHERE j.data_id = d.id AND j.data_type = ANY (%2$L))',
                   tbl, data_types);
    GET DIAGNOSTICS affected = ROW_COUNT;
    total := total + pg_temp.report(affected, format('Deleted %s without journal', tbl));
  END LOOP;
  RETURN total;
END $$;
