---
sidebar_navigation:
  title: Pre-Migration Checklist
description: Checklist of tasks to complete before migrating from Jira to OpenProject
keywords: Jira migration, pre-migration checklist
---

# Jira to OpenProject Pre-Migration Checklist

Actions to take in Jira, in OpenProject and in your migration planning before you start an import run, to reduce the number of surprises and manual clean-up steps afterward.

## Jira/instance-side prerequisites

- [ ] Confirm your Jira instance is Server/Data Center version 8.x, 9.x, 10.x or 11.x. Cloud is not supported at the moment — plan a different route if you're on Cloud.
- [ ] If your organization logs into OpenProject via LDAP, check whether Jira usernames match your LDAP login names. If they do, flag this to your team now — those users' real LDAP passwords will stop working right after migration until an admin fixes each affected account (see [Post-Migration checklist](../post-migration-checklist/)). Not relevant if you only use local/password accounts.
- [ ] Sync your external user directories (LDAP/AD) in Jira before migrating (Administration → User Management → User Directories → Sync). The migrator reads user data (email, display name) directly from Jira at the time of migration — if the sync is stale, that stale data gets carried over.
- [ ] Run Jira's built-in **Database Integrity Checker** (Administration → System → Integrity Checker) and/or the **Integrity Check for Jira** Marketplace app before migrating. These catch broken/orphaned data (e.g. required fields with no value, dangling references) that could otherwise cause unexpected errors partway through the import.
- [ ] For large migrations, check your Jira instance's capacity for the migration window: heap size, database connection pool, and free disk space. The migrator makes a large number of API calls (per-issue fetches, per-project/issue-type metadata lookups for custom fields), which can strain an under-resourced instance the same way any bulk API consumer would.
- [ ] For large or attachment-heavy migrations, test your network bandwidth beforehand to get a realistic sense of how long the import will take.
- [ ] Back up your Jira instance as well, not just OpenProject — several items in this checklist ask you to make changes in Jira (archiving issues, renaming fields, cleaning up duplicate accounts) before migrating.
- [ ] Identify any external integrations, webhooks, or tools that reference Jira's raw issue/project/comment IDs directly (e.g. custom scripts, reporting tools). These numeric IDs don't carry over to OpenProject — Jira issue *keys* (e.g. `PROJECT-123`) keep working via OpenProject's semantic aliasing, but anything relying on the underlying numeric ID will need to be reconfigured after migration. Make a list now so you know exactly what to go fix afterward, rather than finding out when something breaks.
- [ ] **Check for restricted content in Jira.** The migrator ignores access restrictions on individual items: issues with a Security Level, comments restricted to a role or group, and worklogs restricted to a role or group are all imported without restriction. Afterwards, everyone who can see work packages, comments or time entries in the project can see them, including all users with the automatically created **JiraMember** role. Find out whether the projects you migrate use any of these (e.g. with JQL such as `level is not EMPTY` for Security Levels), and decide whether to remove or edit the content in Jira first, or to exclude the affected projects from the migration.

## Sprints (Jira Software)

Only relevant if you want to import sprints. None of these requirements stops the import when it is missing: the affected sprints are left out, with only a warning in the server log. See [Sprints and agile data migration](../sprints-and-agile-data/) for how sprints are imported.

- [ ] **Check that Jira Software is installed with a valid license.** Sprints are only available through the Jira Software (Agile) API. On Jira without Jira Software, or with an expired Jira Software license, the import still completes, but without any sprints. The only trace is a warning in the server log: `Jira Agile API unavailable, no sprints are imported`.
- [ ] **Make sure the token user can open every Scrum board of the projects you import.** A Jira administrator cannot see every board automatically: a board is visible to a user only if its saved filter is shared with them. The migrator finds sprints through the boards the token user can see. It also fetches sprints by ID when an imported issue names one, but Jira refuses that too when the token user cannot see the board the sprint was created on. Such sprints are skipped with a `Skipping sprint` warning in the server log, and their issues are imported without a sprint.
- [ ] **Check that the Sprint field is not hidden on the issues.** Sprints and assignments are read from the Sprint field of the imported issues. If the field is hidden in a project's field configuration, that project gets no sprints.

## Confirm you can accept what doesn't yet migrate

Review this against how your teams actually use Jira. If anything here would be a blocker, get in touch with us before migrating.

**Not migrated at all, for any issue:**

- [ ] Votes (workaround: the number of votes is migrated into the custom field "Votes migrated from Jira", open feature request: [OP-3251](https://community.openproject.org/projects/OP/work_packages/OP-3251))
- [ ] Security Level (Planned: [JIM-219](https://community.openproject.org/projects/JIM/work_packages/JIM-219)) - **Note: The Security Level is currently ignored. Thus, issues with a Security Level set will be imported as regular work packages at this point.**
- [ ] Visibility settings of comments (Planned: [JIM-335](https://community.openproject.org/projects/JIM/work_packages/JIM-335)) - **Note: The visibility setting is currently ignored. Thus, comments with a viewing restriction will be imported as regular comment at this point.**
- [ ] Visibility settings of work logs (Planned: [JIM-354](https://community.openproject.org/projects/JIM/work_packages/JIM-354)) - **Note: The visibility setting is currently ignored. Thus, work logs with a viewing restriction will be imported as regular work logs at this point.**
- [ ] Issue link types other than "Relates To", "Blocks" and "Duplicate", including custom link types. (Planned: [JIM-271](https://community.openproject.org/projects/JIM/work_packages/JIM-271))
- [ ] Multiple links between the same two issues. (Planned: [JIM-355](https://community.openproject.org/projects/JIM/work_packages/JIM-355))
- [ ] Archived issues (skipped entirely, don't appear in OpenProject in any form)

**Not migrated, specific to custom fields:**

- [ ] Epic Link / Epic Name
- [ ] User picker / multi-user picker values, unless the referenced user is also referenced elsewhere on an imported issue (as creator, reporter, assignee, watcher, comment, attachment, worklog or history author, or an @mention). Otherwise the value comes across empty, with no reliable way to prevent this in advance.
- [ ] Version-picker
- [ ] Project-picker
- [ ] Any third-party plugin-provided custom field type e.g. Scripted Fields
- [ ] Per-context custom field values (Jira Field Contexts) - At the moment OpenProject does not support different option sets per project or issue type; a custom field's options are always global.

**Not migrated, beyond individual issues:**

- [ ] Workflows (which status transitions are allowed for which roles) (planned: [JIM-153](https://community.openproject.org/projects/JIM/work_packages/JIM-153)). Each imported project gets its own variant of every type it uses, with its own workflow, so you can recreate different Jira workflow schemes per project after the migration.
- [ ] Permission schemes / roles (planned: [JIM-97](https://community.openproject.org/projects/JIM/work_packages/JIM-97))
- [ ] Agile boards (Scrum/Kanban setup, filters, swimlanes) (planned: [JIM-106](https://community.openproject.org/projects/JIM/work_packages/JIM-106))
- [ ] Other agile data: backlog order, sprint history, sprints without imported issues, sprint reports and charts, epic links and Advanced Roadmaps data. See [Agile data that is currently not migrated](../sprints-and-agile-data/#agile-data-that-is-currently-not-migrated) for the full list.
- [ ] Integration with Confluence (planned: [JIM-193](https://community.openproject.org/projects/JIM/work_packages/JIM-193))
- [ ] Any Marketplace app data (e.g. Tempo time tracking, Xray/Zephyr test management, Structure hierarchies) — the migrator only handles core Jira issue/project/user data and the specific custom field types listed above. Inventory which apps your teams actually depend on and decide separately how to handle each one's data.

For anything on this list your teams actually rely on, decide now how you'll handle it — export it separately, accept the loss, or plan to recreate it manually after migration (see the [Post-Migration checklist](../post-migration-checklist/) for what that looks like). Don't discover this after the fact.

## Preparation

- [ ] For anything you decided to keep from the "what doesn't migrate" review above, export it separately now (e.g. via CSV) before you lose easy access to it.
- [ ] **Note your Jira priority order (severity ranking) before migrating.** The migrator doesn't preserve priority order, colors, or icons — only the name. Since OpenProject falls back to whichever priority is first in the list when an issue has none set, you'll likely need to manually reorder priorities in OpenProject afterward to match your actual severity ranking.
- [ ] **Note which issue type is the default per project, if that matters to you.** No migrated type is marked as default, regardless of what was default in Jira — you'll need to set this manually in OpenProject after migration.
- [ ] **Decide whether to import Jira's resolution fields.** By default, the resolution is appended to the status name (e.g. "Done - Fixed"), which creates an additional status per status/resolution combination and the resolution date is imported as a custom field. If you don't need this, select **Exclude resolution fields for this configuration** in the import configuration to keep your status list lean.

## OpenProject-side prerequisites

- [ ] Confirm your Jira instance is reachable from OpenProject by using [the connection test](../#connection-check).
- [ ] If you're on an OpenProject Enterprise plan, check your available user seats against the number of currently-active Jira users you're about to migrate. Not relevant if you're on the free Community edition. Increase your seat count before the migration.
- [ ] **Enable project-based semantic identifiers** in OpenProject.
- [ ] **Take a full OpenProject backup.** Approving an import run is irreversible; reverting is only possible while the run is still "in review."
- [ ] **Allow project-specific variants for existing types the import will reuse.** Jira issue types are matched to OpenProject types by name, and the import gives each project its own variant of the type. If **Allow project-specific variants** is turned off for a matching type, the import stops with an error at the first issue of that type. Turn it on in the type's settings, or rename the issue type in Jira.
- [ ] **Audit existing OpenProject custom fields** for name collisions with fields you expect to import. A same-name field of the same format is reused rather than duplicated, and for List and Hierarchy fields that happens only when the existing field's options already cover every value the import needs — otherwise you get an auto-renamed extra field (e.g., My Field (2)).
- [ ] **If your users and groups come from an external directory, sync them into OpenProject before migrating**, for example through LDAP group synchronization with user creation enabled, or SCIM. The migrator matches users by email address and groups by name, so it then reuses the existing accounts and groups instead of creating local ones. If accounts are only created on a user's first login (LDAP without group synchronization, or single sign-on), ask your users to log in to OpenProject once before the migration. Users who haven't logged in get a local account from the migrator. See [External directories](../users-groups-permissions/#external-directories).
- [ ] **Check for Jira group names that collide with existing, unrelated OpenProject groups.** Groups are matched/created by name — if you already have an OpenProject group called e.g. "Developers" that has nothing to do with Jira, and Jira also has a "Developers" group, the migrator will add Jira members into your existing group rather than keeping them separate. Rename one side beforehand if that's not what you want.
- [ ] Decide now whether you have (or plan to buy) the **Enterprise custom-field-hierarchies add-on** — it changes how cascading-select fields import (native hierarchy vs. flattened list), and there is no automated way right now to change this afterwards.

## Jira data clean-up

- [ ] To reduce what gets imported, archive unwanted issues in Jira first. Archived issues are skipped by the migration.
- [ ] Check that all Jira project keys are 10 characters or shorter. OpenProject's project identifiers are limited to 10 characters as per Jira default. Projects with a longer key cannot be imported. Shorten any long project keys in Jira before migrating. Confirmed bug: [JIM-172](https://community.openproject.org/projects/JIM/work_packages/JIM-172).
- [ ] Check that all Jira project keys only contain uppercase letters, digits, and underscore and that they start with a letter (Regular expression: `\A[A-Z][A-Z0-9_]*\z`). Jira's default rules already enforce this, but a custom `jira.projectkey.pattern` can override it. OpenProject currently does not support other formats: [JIM-190](https://community.openproject.org/projects/JIM/work_packages/JIM-190).
- [ ] Check that no Jira project key is a reserved OpenProject identifier (`NEW`, `MENU`, `QUERIES`, `FILTERS`, `IDENTIFIER_UPDATE_DIALOG`, `IDENTIFIER_SUGGESTION`) or matches the current or a former identifier of an existing OpenProject project, regardless of case. Such projects cannot be imported. Former identifiers stay reserved after a project has been renamed.
- [ ] If Labels-type custom fields are in use, be aware the migrator can only recover option values that actually appear on an imported issue — Jira exposes no allowed values for them, so values that exist in your data but on no imported issue won't come across as selectable options. If you want them migrated to OpenProject, add the values at least temporarily to at least one Jira issue. Option-based fields (select, radio button, multi-select, checkbox, cascading select) are not affected: their full option set comes across, used or not. The exception is Jira Data Center older than 9.3, where the options have to be read off an edit screen — there, a field on no edit screen reports no options and the same "only what an issue uses" limitation applies.
- [ ] Check that your story points field is numeric and named "Story Points" (not case-sensitive). A field with a different name or type (e.g. "Story Points" as text or select), is not imported into OpenProject's own story points, but as a regular custom field. Rename or convert the field in Jira if needed.
- [ ] Check that your story point values are whole numbers from 0 to 9,999. Fractions are rounded up (e.g. 2.5 becomes 3), and values outside the range are left out of the import. Fix such values in Jira first if you need them exactly.
- [ ] Minimize your Jira data customizations as described [here](https://support.atlassian.com/migration/docs/clean-up-your-server-instance-before-migration/#Minimize-your-Jira-data-customizations).
- [ ] Standardize Type, Status, and Priority names across all projects you intend to migrate together where you actually want them to merge into one OpenProject record. Matching/uniqueness is case-insensitive, but genuinely different spellings (`"To-Do"` vs `"To Do"`, `"Doing"` vs `"In Progress"`) are treated as distinct and will each become their own OpenProject status/type/priority.
- [ ] Standardize Status's categories (i.e. "To Do", "In Progress", "Done") across all projects. Whether a status counts as "closed" in OpenProject is taken from Jira's status category the first time that status is created. If a later project has the same name with a different category, it is not changed again. If this applies to you, either rename one of them in Jira, assign them to the same status category or adapt the resulting `is_closed` value manually afterward.
- [ ] Check Jira usernames for characters other than letters, digits, and `_ - @ . +` or spaces and remove all other characters. OpenProject logins only accept that set. A username with anything else will cause the import to fail. Rename any offending usernames in Jira to only use these characters before migrating. Confirmed bug (comma specifically): [JIM-177](https://community.openproject.org/projects/JIM/work_packages/JIM-177).
- [ ] Strip leading and trailing whitespace from email addresses in Jira before migrating. Confirmed bug (trailing space specifically): [JIM-182](https://community.openproject.org/projects/JIM/work_packages/JIM-182).
- [ ] Check for duplicate emails or logins across different Jira user accounts. Jira can allow this (e.g. across multiple user directories, or leftover accounts from user history), but OpenProject doesn't — email and login must be unique. The importer handles a genuine collision by giving the second account a disambiguated email/login (e.g. `name+JIRAKEY@domain.com`) rather than merging the two people together, but that means one of them ends up with a login that doesn't match what they actually use in Jira. If you don’t want this, clean up duplicate accounts in Jira beforehand so each person has one clearly correct, unique email — or at least know in advance which users will get an auto-generated address so you can communicate it to them.
- [ ] Check for user references that may no longer resolve in Jira — for example, comment authors, attachment authors, or assignees who have since been removed from Jira. They don't abort the import: the importer logs a warning and attributes the affected items to OpenProject's "Deleted user" instead. @mentions inside descriptions/comments fall back to plain text. If you want to keep the original person, re-create the users in Jira or remove the reference from the Jira issue before migrating.
- [ ] Consolidate custom field contexts for select-type and cascading-select fields. If a Jira custom field has different allowed values configured per project or issue type (different "contexts"), each distinct set becomes its own separate OpenProject field. Aligning these into one consistent set of options in Jira beforehand avoids ending up with several OpenProject fields for what's really one field. Note that contexts are only merged across the projects of a single import run: if you migrate in separate batches, each batch groups only the contexts of its own projects, which decides both the option set and whether the field name carries a project-key suffix. A later batch does reuse a field an earlier one created when its options already cover what the batch needs, so identical option sets do not produce a duplicate field.
- [ ] Rewrite descriptions/comments that rely on markup the converter doesn't recognize, if you want to avoid post-migration cleanup: `{info}`/`{warning}`/`{note}`/`{tip}` callout boxes, `{toc}`, and `{expand}`/`{section}`/`{column}` layouts all leave their raw tag text behind unconverted rather than being dropped or styled. If specific issues use these heavily, replacing them with plain text/headings in Jira beforehand avoids leftover clutter in OpenProject. Same applies to bare issue-key links (`[PROJECT-123]`) and attachment links (`[^file.pdf]`) — these come across as plain, non-clickable text, so rewriting them as full URLs in Jira first is the only way to keep them working as links.


## Batching approach

If you're not migrating everything in a single run, decide this deliberately rather than defaulting to "one project at a time" — it affects more than just convenience.

- [ ] **Group projects that share custom field options into the same batch.** Contexts are grouped per run, so importing such projects together is what merges their differing option sets and settles the field naming in one go — see the custom fields clean-up item above. Projects that share identical options are safe to split: a later batch reuses the field an earlier one created instead of adding a duplicate.
- [ ] **Users and groups are safe to split across batches.** If the same person is a member of projects in different batches, they won't end up duplicated — a later batch recognizes their existing OpenProject account (matched by email or login) and reuses it rather than creating a second one. The same applies to groups, matched by name. You don't need every project a person touches in the same batch just to avoid duplicate accounts.
- [ ] **Consider using batches to manage Enterprise seat limits.** Each batch only activates the users it newly creates when you approve it — so if you don't have enough seats to activate everyone in Jira at once, splitting the migration into batches lets you approve and activate people incrementally instead of hitting the seat limit in one go.
- [ ] **Use the same Jira URL for all batches.** Later runs recognize data from earlier runs by the Jira base URL stored with each work package and sprint. If the URL differs (e.g. a different hostname, or access through a proxy in one run only), sprints from earlier runs are not reused and issue links to work packages from earlier runs are dropped.
- [ ] Decide your overall batching approach — project by project, or grouped batches — with the above in mind.
