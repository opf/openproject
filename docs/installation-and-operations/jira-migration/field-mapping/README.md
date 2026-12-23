---
sidebar_navigation:
  title: Field Mapping Reference
description: Reference for how Jira fields are mapped to OpenProject fields during migration
keywords: Jira migration, field mapping
---

# Jira to OpenProject Field Mapping Reference

## Project-level fields

| Jira field               | Becomes in OpenProject          | What you should know                                         |
| ------------------------ | ------------------------------- | ------------------------------------------------------------ |
| Old/renamed project keys | Project identifier              | If a Jira project was renamed, the old key still resolves to the same project afterward |
| Project description      | Project description             | -                                                            |
| Project key              | Project identifier              | -                                                            |
| Project name             | Project name                    | -                                                            |

Every migrated project is created **private** and **active**, with no parent — this isn't based on anything in Jira, it's just how the tool creates them.

## Issue → Work package fields

| Jira field                                         | Becomes in OpenProject    | What you should know                                         |
| -------------------------------------------------- | ------------------------- | ------------------------------------------------------------ |
| Affects Versions                                   | Observed in Versions      | —                                                            |
| Assignee                                           | Assignee                  | —                                                            |
| Attachments                                        | Attachments               | Re-uploaded to the work package, original author preserved where possible |
| Change history (status changes, field edits, etc.) | Activity entries          | Preserved, but grouped more coarsely than Jira's own history — see the [Post-Migration checklist](../post-migration-checklist/) |
| Comments                                           | Activity/notes            | Author and date preserved; text converted from Jira markup; Visibility settings currently ignored   |
| Components                                         | Categories                | Matched by name (not case-sensitive); created automatically if missing. Issues with multiple components get multiple categories assigned. When a component's default assignee type is set to "Component Lead", that user becomes the category's default assignee. Other assignee types (Project Lead, Project Default, Unassigned) are not migrated. |
| Creator                                            | Author                    | —                                                            |
| Description                                        | Description               | Converted from Jira's markup to OpenProject's — headings, bold/italic, links, code/quote blocks, and tables all convert. Some elements don't: `{info}`/`{warning}`/`{note}`/`{tip}` boxes, `{toc}`, and `{expand}`/`{section}`/`{column}` layouts aren't recognized at all — their content is kept, but the raw `{macro}` tag text is left behind, visible and unconverted, rather than being cleanly stripped or styled. Bare issue-key links like `[PROJECT-123]` and attachment links like `[^file.pdf]` are also left as literal, non-clickable text. See the [Pre-Migration checklist](../pre-migration-checklist/) and [Post-Migration checklist](../post-migration-checklist/) |
| Due date                                           | Finish date               | The date is kept as in Jira. Jira has no concept of working days, so every work package is created with **Working days only** switched off. If you add a start date later, the duration counts every calendar day. |
| Environment                                        | Environment               | Imported as a *long text* custom field, when any issue in the project has an environment set. It is displayed in the "Jira Import" section of each work package. |
| Fix Versions                                       | Target versions           | -                                                            |
| Issue creation date                                | Work package created date | -                                                            |
| Issue id                                           | Origin                    | Each work package keeps a reference to its Jira issue: the source ("Jira Data Center"), the internal Jira issue ID, the Jira base URL (host) and a direct link to the issue (`<Jira URL>/browse/<KEY>`). They are shown in the **Origin** section of the work package details, where the ID links to the issue in Jira, and are available in API v3 as `originSource`, `originId`, `originHost` and `originUrl`. The link stops working once Jira is shut down; the ID is kept. |
| Issue key (e.g. `PROJECT-123`)                     | Work package identifier   | Old/renamed issue keys also keep working afterward, the same way as project keys |
| Issue links (blocks, relates to, etc.)             | Relations                 | Jira link types are mapped to OpenProject relation types: "Blocks" → blocks/blocked by, "Duplicate" → duplicates/duplicated by. All other link types → relates to, with Jira's link description (e.g. "is cloned by / clones") stored in the relation's description. Links to issues that are not part of an import from the same Jira instance are skipped. OpenProject allows only one relation between two work packages. If Jira has several links between the same two issues (e.g. "blocks" and "relates to"), only one of them is imported and the others are dropped.|
| Issue type                                         | Type                      | Matched by name (not case-sensitive); a new Type is created automatically if nothing matches, and it's attached to the right projects (mirroring Jira's per-project Issue Type Scheme). Only the name comes across. No migrated type is marked as the project's default, even if it was the default in Jira. Each imported project gets its own variant of every type it uses. The variant has its own form and workflow, copied from the type's defaults, so imported custom fields and workflow transitions do not change the type for other projects. In this workflow, the `JiraMember` role can move between all statuses the type has in the Jira project, and new work packages start in the first of them in the to-do category that isn't read-only in OpenProject. Jira's own transitions are not imported. The type must allow project-specific variants, otherwise the import stops with an error. |
| Labels                                             | Labels                    | Matched by name (not case-sensitive); created automatically if missing. |
| Logged work / time entries                         | Time entries              | Each worklog becomes a time entry of the same user on the work package, keeping its duration, comment and start date and time in the user's OpenProject time zone. No activity is set, and comments longer than 1,000 characters are shortened. Time entry comments in OpenProject are plain text, so Jira formatting in worklog comments, such as bold text, links or mentions, shows as Jira markup (for example `*bold*`). Worklogs restricted to a Jira role or group are migrated too and become visible to everyone allowed to see time entries in the project |
| Original time estimate                             | Work                      | -                                                            |
| Priority                                           | Priority                  | Matched by name (not case-sensitive); created automatically if missing. If an issue has no priority in Jira, OpenProject's default priority is used. Only the name comes across — Jira's severity order, colors, and icons aren't preserved, and this matters beyond appearance: OpenProject falls back to whichever priority ends up first in the list when an issue has none set |
| Remaining time estimate                            | Remaining work            | -                                                            |
| Reporter                                           | Reporter                  | Imported as a read-only attribute which cannot be changed inside OpenProject after the import.|
| Resolution                                         | (Appended to status)      | Jira tracks *why* an issue was closed (Fixed, Won't Fix, Duplicate, Cannot Reproduce) separately from its workflow state (Status). The "Resolution" concept does not exist in OpenProject. Each resolution value is mapped to a dedicated status, where the name is a combination of Status and Resolution (e.g. "Done - Fixed"). Can be turned off per import configuration, in which case only the status name is used. Broader native support is tracked as [FND-231](https://community.openproject.org/projects/FND/work_packages/FND-231). |
| Resolution date                                    | Resolution Date           | Imported as a *datetime* custom field, when any issue in the project has a resolution date set. It is displayed in the "Jira Import" section of each work package. Can be turned off per import configuration. |
| Security Level                                     | **Not migrated**          | - (planned: [JIM-219](https://community.openproject.org/projects/JIM/work_packages/JIM-219))  |
| Sprint                                             | Sprint                    | Only the sprint the issue is currently in. See [Sprints and agile data migration](../sprints-and-agile-data/) |
| Story Points                                       | Story points              | Whole numbers only: fractions are rounded up (e.g. 2.5 -> 3). Values below 0 and above 9,999 are not imported. The field is only visible in projects with the Backlogs module enabled.|
| Status                                             | Status                    | Matched by name (not case-sensitive); created automatically if missing. Includes the statuses of the Jira workflows that no issue currently has, for the issue types used in the imported projects. Every status of the workflow is created without a resolution as well, so "Done" exists next to "Done - Fixed". The status category is set based on Jira's status category: "new" → to-do, "indeterminate" → in progress, "done" → closed, "undefined" → no category. Note that this only happens the *first* time a status with that name is created. If the same status name already exists (e.g. reused across projects with inconsistent status categories), it is reused and the existing category value is kept. |
| Sub-tasks / parent-child links                     | Parent work package       | Jira sub-tasks become child work packages under their parent. The hierarchy is preserved. |
| Summary                                            | Subject                   | -                                                            |
| Votes                                              | Votes migrated from Jira  | Imported as an *integer* custom field, when any issue in the project has at least one vote. Work packages without votes leave it empty. It is displayed in the "Jira Import" section of each work package. |
| Watchers                                           | Watchers                  | Users who only watch an issue are imported as well. All users are added as watchers without receiving a notification. |
| Web links (remote links)                           | External links            | Each web link, for example to a Confluence page or a website, keeps its URL, title, description and application type. Links whose URL is not an http(s) URL are kept and shown as plain text. Jira's relationship (e.g. "mentioned in"), icon and status of a link aren't kept. When links were added or removed in Jira shows in the imported change history. |


## Sprints

Jira sprints become native OpenProject sprints. For the sprint mapping, edge cases, and agile data that is not migrated, see the [Sprints and agile data migration](../sprints-and-agile-data/) documentation.

## Users & groups

For information about which users and groups are imported, how project memberships and roles are set up, and what to consider regarding integration with external directories, see [Users, groups, roles and permissions](../users-groups-permissions/).

| Jira field            | Becomes in OpenProject       | What you should know                                         |
| --------------------- | ---------------------------- | ------------------------------------------------------------ |
| Active flag           | Account status               | Created locked; unlocked automatically only after you Approve the import, and only for users who were active in Jira |
| Display name          | First / last name            | Split automatically; single-word names get used for both     |
| Email                 | Email                        | If a Jira user has no email, a placeholder one is generated so the account can still be created. Not always a direct 1:1 copy of the Jira value — see the email/username collision handling below |
| Jira group membership | OpenProject Group membership | Matched or created by name. Note: pulls in the user's entire Jira group list, not just groups relevant to the migrated projects |
| Username              | Username                     | Not always a direct 1:1 copy either — see the email/username collision handling below |
| Password              | Randomly generated           | Jira passwords can't be migrated, so every new user needs a password reset or invitation afterward (planned: [JIM-116](https://community.openproject.org/projects/JIM/work_packages/JIM-116)) |
| Time zone             | Time zone                    | Taken from Jira when OpenProject offers the same zone, otherwise OpenProject's default is used. Existing accounts that are reused keep their own |

## Custom fields

For field type mapping, supported/unsupported types, and edge cases, see the [Custom fields migration](../custom-fields/) documentation.


------

## Behavior worth knowing about

- **Status/Type/Priority matching ignores case, not spelling.** `"To Do"` and `"TO DO"` will correctly match to the same status. But `"To-Do"` vs `"To Do"`, or `"Doing"` vs `"In Progress"`, will each create their own separate status/type/priority. Standardize naming across Jira projects beforehand if you want them to merge.
- **Change history is grouped, not copied 1:1.** Multiple edits by the same person within the same minute are merged into a single activity entry (unless two of them both touch the description) — so OpenProject's activity tab will look chunkier than Jira's raw history, and won't always render field-change details in OpenProject's usual format.
- **The importer has no concept of LDAP.** Every new user is created as a plain local account with a random password — it's never linked to an LDAP source, even if your OpenProject uses LDAP login. If a Jira username matches a real LDAP login, that person's real LDAP password will stop working after migration, because the newly created local account "claims" the login first. This needs a manual fix per affected account — see the [Pre-Migration checklist](../pre-migration-checklist/) and [Post-Migration checklist](../post-migration-checklist/).
- **Re-running an import is safe for users** — previously imported users aren't duplicated on a retry. The user account itself isn't recreated, but their group membership is re-synced each time.
- **Email/username collisions are resolved, not rejected.** If a Jira user's email already exists in OpenProject, the importer doesn't fail outright. It reuses the existing account if that account isn't already linked to a different Jira user within the same import run; otherwise, it disambiguates by appending the Jira user key to the email (e.g. `email+JIRAKEY@domain.com`) so both accounts can coexist. If a Jira user’s username already exists in OpenProject, the importer disambiguates it by appending the Jira user key to the username (e.g. `name+JIRAKEY`).
- **User activation on Approve is conditional, not automatic.** Every imported user is created `locked`, regardless of their status in Jira. Approving the import only unlocks users who were both (a) newly created by this specific run — not reused from an existing OpenProject account — and (b) marked `active` in Jira. Reused/matched accounts are left exactly as they were.
- **Name splitting is naive.** `firstname`/`lastname` are derived by splitting Jira's `displayName` on the *last* whitespace character — not real name-parsing logic. A single-word display name gets duplicated into both fields. Characters not valid in an OpenProject name are stripped beforehand.
- **Work package sequence counters are backfilled per project after import**, set to the highest sequence number found among the imported work packages — purely so that new work packages created after migration don't collide with an imported identifier.
