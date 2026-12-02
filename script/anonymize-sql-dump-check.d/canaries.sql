-- Canary rows for script/anonymize-sql-dump-check.
--
-- Marker prefixes, matched by the check in the anonymized result:
--   CANARY_PRIVATE_         must be gone after --public-projects-only
--   CANARY_PRIVATE_SECRET_  must be gone in every mode
--   CANARY_PUBLIC_          must survive --public-projects-only
--   CANARY_HASHED_          must be hashed away in the default mode

DO $$
DECLARE
  public_project bigint;
  public_work_package bigint;
  public_journal bigint;
  private_project bigint;
  private_work_package bigint;
  private_journal bigint;
  author bigint;
  work_package_type bigint;
  role bigint;
  old_status bigint;
  new_status bigint;
  shared_form bigint;
  shared_workflow bigint;
  private_workflow bigint;
  unassigned_workflow bigint;
  private_form bigint;
  private_group bigint;
  private_query bigint;
  private_form_query bigint;
  shared_form_query bigint;
  linked_commit bigint;
  private_commit bigint;
  history_label bigint;
  private_label bigint;
  hashed_label bigint;
  contact_label bigint;
  private_automation bigint;
  shared_automation bigint;
  cause_journals bigint[];
  private_sprint bigint;
  private_bucket bigint;
  public_journal_data bigint;
  updated bigint;
  secret_name text;
  secret_marker text;
BEGIN
  -- Prerequisites, looked up so that the file survives reseeding.

  SELECT wp.project_id, wp.id, min(j.id) INTO public_project, public_work_package, public_journal
  FROM work_packages wp
  JOIN projects p ON p.id = wp.project_id
  JOIN journals j ON j.journable_type = 'WorkPackage' AND j.journable_id = wp.id
  WHERE NOT EXISTS (SELECT FROM projects a WHERE a.lft <= p.lft AND a.rgt >= p.rgt AND NOT a.public)
  GROUP BY wp.project_id, wp.id
  ORDER BY wp.id
  LIMIT 1;
  IF public_work_package IS NULL THEN
    RAISE EXCEPTION 'Canaries need a public project with a work package that has a journal.';
  END IF;

  SELECT wp.project_id, wp.id INTO private_project, private_work_package
  FROM work_packages wp
  JOIN projects p ON p.id = wp.project_id
  WHERE EXISTS (SELECT FROM projects a WHERE a.lft <= p.lft AND a.rgt >= p.rgt AND NOT a.public)
  ORDER BY wp.id
  LIMIT 1;
  IF private_work_package IS NULL THEN
    -- The standard seed has no private project, so one that does not contain the public one is turned private.
    SELECT wp.project_id, wp.id INTO private_project, private_work_package
    FROM work_packages wp
    JOIN projects p ON p.id = wp.project_id
    WHERE NOT EXISTS (SELECT FROM projects pub WHERE pub.id = public_project AND p.lft <= pub.lft AND p.rgt >= pub.rgt)
    ORDER BY p.rgt - p.lft, wp.id
    LIMIT 1;
    IF private_work_package IS NULL THEN
      RAISE EXCEPTION 'Canaries need a second project with work packages to turn private.';
    END IF;
    UPDATE projects SET public = false WHERE id = private_project;
  END IF;
  SELECT min(id) INTO private_journal FROM journals
  WHERE journable_type = 'WorkPackage' AND journable_id = private_work_package;

  SELECT min(id) INTO author FROM users WHERE type = 'User';
  SELECT min(id) INTO work_package_type FROM types;
  SELECT min(id) INTO role FROM roles;
  SELECT min(id), max(id) INTO old_status, new_status FROM statuses;
  SELECT min(form_configuration_id), min(workflow_id) INTO shared_form, shared_workflow
  FROM type_variants WHERE project_id IS NULL;
  IF author IS NULL OR work_package_type IS NULL OR role IS NULL OR old_status IS NULL THEN
    RAISE EXCEPTION 'Canaries need a user, a type, a role and a status.';
  END IF;
  IF shared_form IS NULL OR shared_workflow IS NULL THEN
    RAISE EXCEPTION 'Canaries need a type variant that belongs to no project, with its form and workflow.';
  END IF;

  -- A form and a workflow that a type variant outside of any project uses stay.

  INSERT INTO form_configuration_groups (form_configuration_id, position, kind, label, created_at, updated_at)
  SELECT shared_form, coalesce(max(position), 0) + 1, 'attribute', 'CANARY_PUBLIC_FORM_GROUP', now(), now()
  FROM form_configuration_groups
  WHERE form_configuration_id = shared_form;
  UPDATE workflows SET description = 'CANARY_PUBLIC_WORKFLOW' WHERE id = shared_workflow;

  -- The default form stays without any type variant using it.
  -- When a variant of the dump does use it, this marker proves less.

  UPDATE form_configurations SET description = 'CANARY_PUBLIC_FORM_DEFAULT' WHERE is_default;
  GET DIAGNOSTICS updated = ROW_COUNT;
  IF updated = 0 THEN
    RAISE EXCEPTION 'Canaries need a default form.';
  END IF;

  -- A type variant of a private project takes its own workflow and form with it.

  INSERT INTO workflows (name, description, created_at, updated_at)
  VALUES ('CANARY_PRIVATE_WORKFLOW', 'CANARY_PRIVATE_WORKFLOW_DESCRIPTION', now(), now())
  RETURNING id INTO private_workflow;
  INSERT INTO workflows_status_transitions (old_status_id, new_status_id, role_id, workflow_id)
  VALUES (old_status, new_status, role, private_workflow);

  INSERT INTO form_configurations (name, description, is_default, created_at, updated_at)
  VALUES ('CANARY_PRIVATE_FORM', 'CANARY_PRIVATE_FORM_DESCRIPTION', false, now(), now())
  RETURNING id INTO private_form;
  INSERT INTO form_configuration_groups (form_configuration_id, position, kind, label, created_at, updated_at)
  VALUES (private_form, 1, 'attribute', 'CANARY_PRIVATE_FORM_GROUP', now(), now())
  RETURNING id INTO private_group;
  INSERT INTO form_configuration_attributes (form_configuration_id, form_configuration_group_id, position, attribute_key,
                                             created_at, updated_at)
  VALUES (private_form, private_group, 1, 'subject', now(), now());

  INSERT INTO queries (name, user_id, include_subprojects, created_at, updated_at)
  VALUES ('CANARY_PRIVATE_FORM_QUERY', author, false, now(), now())
  RETURNING id INTO private_form_query;
  INSERT INTO form_configuration_groups (form_configuration_id, position, kind, label, query_id, created_at, updated_at)
  VALUES (private_form, 2, 'query', 'CANARY_PRIVATE_FORM_QUERY_GROUP', private_form_query, now(), now());

  INSERT INTO type_variants (type_id, project_id, variant_name, workflow_id, form_configuration_id, created_at, updated_at)
  VALUES (work_package_type, private_project, 'CANARY_PRIVATE_VARIANT', private_workflow, private_form, now(), now());

  -- A workflow and a form that no type variant uses cannot be told apart from leftovers of private projects.

  INSERT INTO workflows (name, created_at, updated_at)
  VALUES ('CANARY_PRIVATE_WORKFLOW_UNASSIGNED', now(), now())
  RETURNING id INTO unassigned_workflow;
  INSERT INTO workflows_status_transitions (old_status_id, new_status_id, role_id, workflow_id)
  VALUES (old_status, new_status, role, unassigned_workflow);
  INSERT INTO form_configurations (name, is_default, created_at, updated_at)
  VALUES ('CANARY_PRIVATE_FORM_UNASSIGNED', false, now(), now());

  -- A query that belongs to no project stays with the query group of a form that stays.

  INSERT INTO queries (name, user_id, include_subprojects, created_at, updated_at)
  VALUES ('CANARY_PUBLIC_FORM_QUERY', author, false, now(), now())
  RETURNING id INTO shared_form_query;
  INSERT INTO form_configuration_groups (form_configuration_id, position, kind, label, query_id, created_at, updated_at)
  SELECT shared_form, coalesce(max(position), 0) + 1, 'query', 'CANARY_PUBLIC_FORM_QUERY_GROUP', shared_form_query, now(), now()
  FROM form_configuration_groups
  WHERE form_configuration_id = shared_form;

  -- Queries that no form group owns stay, in a public project and outside of any project.

  INSERT INTO queries (project_id, name, user_id, include_subprojects, created_at, updated_at)
  VALUES (public_project, 'CANARY_PUBLIC_QUERY_STANDALONE', author, false, now(), now()),
         (NULL, 'CANARY_PUBLIC_QUERY_GLOBAL', author, false, now(), now());

  -- A form that stays can embed a query of a private project.

  INSERT INTO queries (project_id, name, user_id, include_subprojects, created_at, updated_at)
  VALUES (private_project, 'CANARY_PRIVATE_QUERY', author, false, now(), now())
  RETURNING id INTO private_query;
  INSERT INTO form_configuration_groups (form_configuration_id, position, kind, label, query_id, created_at, updated_at)
  SELECT shared_form, coalesce(max(position), 0) + 1, 'query', 'CANARY_PRIVATE_QUERY_GROUP', private_query, now(), now()
  FROM form_configuration_groups
  WHERE form_configuration_id = shared_form;

  -- Commits stay only when a remaining work package links them, and never keep their author.
  -- The address inside the kept message is user-written content that the scan lists for review.

  INSERT INTO gitlab_commits (sha, message, author_name, author_email, authored_at, repository, gitlab_html_url,
                              created_at, updated_at)
  VALUES ('ca11a27000000000000000000000000000000001',
          E'CANARY_PUBLIC_COMMIT_MESSAGE\n\nCo-authored-by: Bob Builder <bob.builder@acme-corp.io>',
          'CANARY_PRIVATE_COMMIT_AUTHOR_NAME', 'CANARY_PRIVATE_COMMIT_AUTHOR@acme-corp.io', now(), 'acme/app',
          'https://gitlab.acme-corp.io/acme/app/-/commit/ca11a27000000000000000000000000000000001', now(), now())
  RETURNING id INTO linked_commit;
  INSERT INTO gitlab_commits (sha, message, author_name, author_email, authored_at, repository, gitlab_html_url,
                              created_at, updated_at)
  VALUES ('ca11a27000000000000000000000000000000002', 'CANARY_PRIVATE_COMMIT_MESSAGE',
          'CANARY_PRIVATE_COMMIT_AUTHOR_NAME', 'CANARY_PRIVATE_COMMIT_AUTHOR@acme-corp.io', now(), 'acme/app',
          'https://gitlab.acme-corp.io/acme/app/-/commit/ca11a27000000000000000000000000000000002', now(), now())
  RETURNING id INTO private_commit;
  INSERT INTO gitlab_commits (sha, message, author_name, author_email, authored_at, repository, gitlab_html_url,
                              created_at, updated_at)
  VALUES ('ca11a27000000000000000000000000000000003', 'CANARY_PRIVATE_COMMIT_UNLINKED_MESSAGE',
          'CANARY_PRIVATE_COMMIT_AUTHOR_NAME', 'CANARY_PRIVATE_COMMIT_AUTHOR@acme-corp.io', now(), 'acme/app',
          'https://gitlab.acme-corp.io/acme/app/-/commit/ca11a27000000000000000000000000000000003', now(), now());
  INSERT INTO gitlab_commits_work_packages (gitlab_commit_id, work_package_id, created_at, updated_at)
  VALUES (linked_commit, public_work_package, now(), now()),
         (private_commit, private_work_package, now(), now());

  -- Labels stay when a remaining work package uses them now or did in its history.

  INSERT INTO labels (name, author_id, created_at, updated_at)
  VALUES ('CANARY_PUBLIC_LABEL_HISTORY', author, now(), now())
  RETURNING id INTO history_label;
  INSERT INTO label_journals (journal_id, label_id) VALUES (public_journal, history_label);

  INSERT INTO labels (name, author_id, created_at, updated_at)
  VALUES ('CANARY_PRIVATE_LABEL', author, now(), now())
  RETURNING id INTO private_label;
  INSERT INTO labelings (label_id, labelable_type, labelable_id, created_at, updated_at)
  VALUES (private_label, 'WorkPackage', private_work_package, now(), now());
  IF private_journal IS NOT NULL THEN
    INSERT INTO label_journals (journal_id, label_id) VALUES (private_journal, private_label);
  END IF;

  INSERT INTO labels (name, author_id, created_at, updated_at)
  VALUES ('CANARY_PRIVATE_LABEL_UNUSED', author, now(), now());

  -- Placeholder users describe real people in free text and in their filter.

  UPDATE placeholder_user_details
  SET description = 'CANARY_PRIVATE_PLACEHOLDER_DESCRIPTION',
      user_filter = '[{"values": ["CANARY_PRIVATE_PLACEHOLDER_FILTER"], "operator": "~", "attribute": "name"}]';
  GET DIAGNOSTICS updated = ROW_COUNT;
  IF updated = 0 THEN
    INSERT INTO placeholder_user_details (principal_id, user_filter, description, created_at, updated_at)
    VALUES (author, '[{"values": ["CANARY_PRIVATE_PLACEHOLDER_FILTER"], "operator": "~", "attribute": "name"}]',
            'CANARY_PRIVATE_PLACEHOLDER_DESCRIPTION', now(), now());
  END IF;

  -- An automation limited only to private projects goes with its actions; one that also applies to a public
  -- project, or to every project, stays.

  INSERT INTO automations (name, description, position)
  VALUES ('CANARY_PRIVATE_AUTOMATION', 'CANARY_PRIVATE_AUTOMATION_DESCRIPTION', 97)
  RETURNING id INTO private_automation;
  INSERT INTO automations_projects (project_id, automation_id) VALUES (private_project, private_automation);
  INSERT INTO automation_actions (automation_id, type, options, position, created_at, updated_at)
  VALUES (private_automation, 'Automations::Actions::Canary', '{"text": "CANARY_PRIVATE_AUTOMATION_ACTION"}', 1,
          now(), now());

  INSERT INTO automations (name, position)
  VALUES ('CANARY_PUBLIC_AUTOMATION_SHARED', 98)
  RETURNING id INTO shared_automation;
  INSERT INTO automations_projects (project_id, automation_id)
  VALUES (private_project, shared_automation), (public_project, shared_automation);

  INSERT INTO automations (name, position) VALUES ('CANARY_PUBLIC_AUTOMATION_GLOBAL', 99);

  -- Causes of journals that stay carry data of integrations whose tables public mode deletes.

  SELECT array_agg(id ORDER BY id) INTO cause_journals
  FROM (SELECT j.id FROM journals j
        JOIN work_packages wp ON wp.id = j.journable_id
        WHERE j.journable_type = 'WorkPackage' AND wp.project_id = public_project AND NOT j.restricted
        ORDER BY j.id
        LIMIT 3) public_journals;
  IF coalesce(array_length(cause_journals, 1), 0) < 3 THEN
    RAISE EXCEPTION 'Canaries need three journals of work packages in a public project.';
  END IF;

  UPDATE journals SET cause = jsonb_build_object('type', 'email', 'sender_address', 'CANARY_PRIVATE_CAUSE_SENDER@acme-corp.io',
                                                 'canary_kept', 'CANARY_PUBLIC_CAUSE_KEPT')
  WHERE id = cause_journals[1];
  UPDATE journals SET cause = jsonb_build_object('type', 'squashtm_requirement_linked', 'squashtm_requirement_id', 4242,
                                                 'squashtm_requirement_name', 'CANARY_PRIVATE_CAUSE_SQUASHTM_NAME',
                                                 'squashtm_requirement_reference', 'CANARY_PRIVATE_CAUSE_SQUASHTM_REFERENCE')
  WHERE id = cause_journals[2];
  UPDATE journals SET cause = jsonb_build_object(
    'type', 'import',
    'import_history', jsonb_build_array(jsonb_build_object(
      'author_name', 'CANARY_PRIVATE_CAUSE_IMPORT_AUTHOR',
      'items', jsonb_build_array(jsonb_build_object('field', 'assignee', 'fromString', 'CANARY_PRIVATE_CAUSE_IMPORT_FROM',
                                                    'toString', 'CANARY_PRIVATE_CAUSE_IMPORT_TO')))))
  WHERE id = cause_journals[3];

  -- A journal of a public work package can point at a sprint and a bucket of a private project.

  SELECT j.data_id INTO public_journal_data FROM journals j
  WHERE j.journable_type = 'WorkPackage' AND j.journable_id = public_work_package
    AND j.data_type = 'Journal::WorkPackageJournal' AND NOT j.restricted
  ORDER BY j.version
  LIMIT 1;
  IF public_journal_data IS NULL THEN
    RAISE EXCEPTION 'Canaries need a work package journal of a work package in a public project.';
  END IF;

  INSERT INTO sprints (name, project_id, created_at, updated_at)
  VALUES ('CANARY_PRIVATE_SPRINT', private_project, now(), now())
  RETURNING id INTO private_sprint;
  INSERT INTO backlog_buckets (name, project_id, created_at, updated_at)
  VALUES ('CANARY_PRIVATE_BACKLOG_BUCKET', private_project, now(), now())
  RETURNING id INTO private_bucket;
  UPDATE work_package_journals SET sprint_id = private_sprint, backlog_bucket_id = private_bucket
  WHERE id = public_journal_data;
  GET DIAGNOSTICS updated = ROW_COUNT;
  IF updated = 0 THEN
    RAISE EXCEPTION 'Canaries need the work package journal data row %, which is missing.', public_journal_data;
  END IF;

  -- Label names are user-written content: a mail address in one is listed for review, not rejected.

  INSERT INTO labels (name, author_id, created_at, updated_at)
  VALUES ('CANARY_PUBLIC_LABEL_CONTACT label.contact@acme-corp.io', author, now(), now())
  RETURNING id INTO contact_label;
  INSERT INTO labelings (label_id, labelable_type, labelable_id, created_at, updated_at)
  VALUES (contact_label, 'WorkPackage', public_work_package, now(), now());

  -- Tables that every mode empties. The token is assembled here so that secret scanners do not flag this file.

  INSERT INTO webhooks_webhooks (name, url, description, secret, enabled, all_projects, created_at, updated_at)
  VALUES ('CANARY_PRIVATE_SECRET_WEBHOOK',
          'https://CANARY_PRIVATE_SECRET_URL_USER:hunter2@hooks.acme-corp.io/in',
          'Ask CANARY_PRIVATE_SECRET_EMAIL@acme-corp.io',
          'glpat-' || 'CANARY_PRIVATE_SECRET_TOKEN', false, false, now(), now());
  INSERT INTO tokens (user_id, type, value)
  VALUES (author, 'Token::API', 'CANARY_PRIVATE_SECRET_API_TOKEN');

  -- Secret settings that every mode deletes, whether or not the dump already has them.

  FOR secret_name, secret_marker IN
    VALUES ('smtp_password', 'CANARY_PRIVATE_SECRET_SMTP_PASSWORD'),
           ('web_push_vapid_private_key', 'CANARY_PRIVATE_SECRET_VAPID_PRIVATE_KEY')
  LOOP
    UPDATE settings SET value = secret_marker WHERE name = secret_name;
    GET DIAGNOSTICS updated = ROW_COUNT;
    IF updated = 0 THEN
      INSERT INTO settings (name, value) VALUES (secret_name, secret_marker);
    END IF;
  END LOOP;

  -- Extracted attachment text is cleared in every mode, the attachment itself stays.

  INSERT INTO attachments (container_id, container_type, filename, author_id, created_at, updated_at, fulltext)
  VALUES (public_work_package, 'WorkPackage', 'CANARY_PUBLIC_ATTACHMENT.txt', author, now(), now(),
          'CANARY_PRIVATE_SECRET_FULLTEXT');

  -- A plain text column on a row that stays, so only hashing can remove the marker.

  INSERT INTO labels (name, author_id, created_at, updated_at)
  VALUES ('CANARY_HASHED_LABEL', author, now(), now())
  RETURNING id INTO hashed_label;
  INSERT INTO labelings (label_id, labelable_type, labelable_id, created_at, updated_at)
  VALUES (hashed_label, 'WorkPackage', public_work_package, now(), now());
END $$;
