DO $$
DECLARE unknown text;
BEGIN
  SELECT string_agg(t.table_name::text, ', ' ORDER BY t.table_name) INTO unknown
  FROM information_schema.tables t
  WHERE t.table_schema = 'public' AND t.table_type = 'BASE TABLE'
    AND NOT EXISTS (SELECT FROM table_manifest m WHERE m.table_name = t.table_name::text);
  IF unknown IS NOT NULL THEN
    RAISE EXCEPTION 'Tables without an action in script/anonymize-sql-dump.d/manifest.txt: %. Classify them before you share a dump.', unknown
      USING HINT = format('Add a line such as "%s delete" there; see script/anonymize-sql-dump.d/README.md for the actions.',
                          split_part(unknown, ', ', 1));
  END IF;

  SELECT string_agg(c.column_name::text, ', ' ORDER BY c.column_name) INTO unknown
  FROM information_schema.columns c
  WHERE c.table_schema = 'public' AND c.table_name = 'users'
    AND c.column_name::text <> ALL (ARRAY[
      'id', 'login', 'firstname', 'lastname', 'mail', 'admin', 'status', 'last_login_on', 'language', 'ldap_auth_source_id',
      'created_at', 'updated_at', 'type', 'identity_url', 'mail_notification', 'first_login', 'failed_login_count',
      'last_failed_login_on', 'force_password_change', 'consented_at', 'webauthn_id']);
  IF unknown IS NOT NULL THEN
    RAISE EXCEPTION 'Columns of users that the anonymization does not know: %. Anonymize or allow them before you share a dump.', unknown
      USING HINT = 'Add them to the allow-list in script/anonymize-sql-dump.d/public_projects.sql, and an UPDATE there if they hold personal data.';
  END IF;
END $$;

CREATE TEMP TABLE dropped_foreign_keys AS
  SELECT conrelid::regclass::text AS tbl, conname, pg_get_constraintdef(oid) AS definition
  FROM pg_constraint
  WHERE contype = 'f' AND connamespace = 'public'::regnamespace;

DO $$
DECLARE fk record;
BEGIN
  FOR fk IN SELECT * FROM dropped_foreign_keys LOOP
    EXECUTE format('ALTER TABLE %s DROP CONSTRAINT %I', fk.tbl, fk.conname);
  END LOOP;
END $$;

CREATE TEMP TABLE form_group_queries (id bigint PRIMARY KEY);
CREATE TEMP TABLE project_limited_automations (id bigint PRIMARY KEY);
DO $$
BEGIN
  IF pg_temp.column_exists('form_configuration_groups', 'query_id') THEN
    INSERT INTO form_group_queries SELECT DISTINCT query_id FROM form_configuration_groups WHERE query_id IS NOT NULL;
  END IF;
  IF pg_temp.column_exists('automations_projects', 'automation_id') THEN
    INSERT INTO project_limited_automations
    SELECT DISTINCT automation_id FROM automations_projects WHERE automation_id IS NOT NULL AND project_id IS NOT NULL;
  END IF;
END $$;

DO $$
DECLARE affected bigint;
        integration_cause_keys text[] := ARRAY['import_history', 'sender_address', 'squashtm_requirement_name',
                                               'squashtm_requirement_reference'];
BEGIN
  PERFORM pg_temp.delete_all(table_name) FROM table_manifest WHERE action = 'delete' ORDER BY table_name;

  DELETE FROM rates WHERE type IN ('HourlyRate', 'DefaultHourlyRate');
  GET DIAGNOSTICS affected = ROW_COUNT;
  RAISE NOTICE 'Deleted hourly rates: %', affected;
  UPDATE time_entries SET rate_id = NULL, costs = NULL, overridden_costs = NULL;
  UPDATE time_entry_journals SET rate_id = NULL, costs = NULL, overridden_costs = NULL;
  UPDATE labor_budget_items SET amount = NULL;

  UPDATE users SET ldap_auth_source_id = NULL;
  UPDATE users
  SET login = 'user' || id, firstname = 'User', lastname = id::text, mail = 'user' || id || '@example.com', identity_url = NULL
  WHERE type = 'User';
  GET DIAGNOSTICS affected = ROW_COUNT;
  RAISE NOTICE 'Anonymized users: %', affected;
  UPDATE users SET lastname = 'Placeholder ' || id WHERE type = 'PlaceholderUser';
  IF pg_temp.column_exists('meeting_participants', 'email') THEN
    UPDATE meeting_participants SET email = 'participant' || id || '@example.com' WHERE email IS NOT NULL;
  END IF;
  IF pg_temp.column_exists('gitlab_users', 'gitlab_email') THEN
    UPDATE gitlab_users SET gitlab_email = 'gitlab-user' || id || '@example.com' WHERE gitlab_email IS NOT NULL;
  END IF;
  IF pg_temp.column_exists('gitlab_commits', 'author_email') THEN
    UPDATE gitlab_commits SET author_email = 'commit-author' || id || '@example.com', author_name = 'Commit Author ' || id;
  END IF;
  IF pg_temp.column_exists('placeholder_user_details', 'description') THEN
    UPDATE placeholder_user_details SET description = NULL;
  END IF;
  IF pg_temp.column_exists('placeholder_user_details', 'user_filter') THEN
    UPDATE placeholder_user_details SET user_filter = '[]'::jsonb;
  END IF;
  IF pg_temp.column_exists('repositories', 'password') THEN
    UPDATE repositories SET login = NULL, password = NULL;
  END IF;

  DELETE FROM projects p
  WHERE EXISTS (SELECT FROM projects a WHERE a.lft <= p.lft AND a.rgt >= p.rgt AND NOT a.public);
  GET DIAGNOSTICS affected = ROW_COUNT;
  RAISE NOTICE 'Deleted projects that are not public or are below a project that is not public: %', affected;

  IF pg_temp.column_exists('journals', 'restricted') THEN
    DELETE FROM journals WHERE restricted;
    GET DIAGNOSTICS affected = ROW_COUNT;
    RAISE NOTICE 'Deleted internal comments: %', affected;
  END IF;

  IF pg_temp.column_exists('journals', 'cause') THEN
    UPDATE journals SET cause = cause - integration_cause_keys
    WHERE jsonb_typeof(cause) = 'object' AND cause ?| integration_cause_keys;
    GET DIAGNOSTICS affected = ROW_COUNT;
    RAISE NOTICE 'Removed integration data from journal causes: %', affected;
  END IF;
END $$;

DO $$
DECLARE pass integer := 0; affected bigint;
BEGIN
  LOOP
    pass := pass + 1;
    affected := pg_temp.prune_pass();
    RAISE NOTICE 'Pass %: deleted or unlinked % rows', pass, affected;
    EXIT WHEN affected = 0;
  END LOOP;
END $$;

DO $$
DECLARE fk record;
BEGIN
  FOR fk IN SELECT * FROM dropped_foreign_keys LOOP
    EXECUTE format('ALTER TABLE %s ADD CONSTRAINT %I %s', fk.tbl, fk.conname, fk.definition);
  END LOOP;
  RAISE NOTICE 'Kept public projects: %', (SELECT count(*) FROM projects);
END $$;
