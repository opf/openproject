---
sidebar_navigation:
  title: Users, groups, roles and permissions
description: How the Jira Migrator handles users, groups, project memberships, roles and permissions, and what to consider when users and groups come from an external directory.
keywords: Jira migration, Jira users, Jira groups, Jira project roles, permission schemes, JiraMember, LDAP, SCIM, single sign-on, external directory
---

# Users, groups, roles and permissions in a Jira migration

This page explains how the Jira Migrator handles users, groups, project memberships, roles and permissions, and what to consider if your users and groups are managed in an external directory such as LDAP or an identity provider with SCIM.

For the field-by-field mapping of user and group data, see [Users & groups in the field mapping reference](../field-mapping/#users--groups).

> [!NOTE]
> The handling of users, groups and roles is being reworked. This page describes the current behavior. See [Planned changes](#planned-changes) for what is coming.

## How permissions work in Jira and OpenProject

Jira and OpenProject use different permission models, so there is no one-to-one mapping between them.

**In Jira:**

- A **permission scheme** grants each project permission (for example *Browse Projects* or *Edit Issues*) to grantees, e.g. project roles, groups or single users.
- Each project uses exactly one permission scheme, and several projects can share one.
- **Project roles** (for example *Developers*) are defined once for the whole instance, but their members are set per project. The same role can have different permissions in projects that use different permission schemes, and different members in projects that share a scheme.
- **Issue security levels** restrict who can see individual issues. **Comments and worklogs** can be restricted to a single group or project role.

**In OpenProject:**

- A [role](../../../system-admin-guide/users-permissions/roles-permissions/) is a set of permissions, defined once for the whole instance. It means the same in every project.
- A project **membership** gives a user or [group](../../../system-admin-guide/users-permissions/groups/) one or more roles in one project. Group members get the group's roles.
- There are no permission schemes. Administrators and global roles cover instance-wide permissions.
- Comments can be marked as internal, so that only roles with **View internal comments** can see them (Enterprise add-on). Restricting individual work packages, or comments and time entries to a specific group or role, isn't available.

## What the Jira Migrator does today

### Users

- **Only involved users are imported.** A Jira user is imported if they appear in an imported issue, for example as creator, reporter, assignee, watcher, author of a comment, attachment or worklog, in the change history, or as an @mention. The migrator does not import your whole Jira user directory, and users who hold a project role but never appear in an imported issue are not imported.
- **Existing accounts are reused.** A Jira user is matched to an existing OpenProject user by email address. Users are not matched by login, even if Jira and OpenProject use the same usernames. If no account matches, a new local account is created.
- **New accounts are locked until you approve the import.** On approval, only accounts that are active in Jira are unlocked. Users who are disabled in Jira stay locked, so they keep their name on their work but don't count towards your Enterprise license. Reused accounts keep their data and account status.
- **Users that Jira cannot return** (for example accounts deleted from Jira) are replaced by OpenProject's **Deleted user** in the imported data. Watchers that are not found are dropped.
- **Passwords are not migrated.** New accounts get a random password and need a password reset or invitation after the import.

For how names, email addresses and usernames are mapped, and how email and username collisions are resolved, see [Users & groups in the field mapping reference](../field-mapping/#users--groups).

### Groups

- For every imported user, the migrator takes **all Jira groups the user belongs to**, not only groups that are relevant to the imported projects. Each group is matched to an existing OpenProject group with the same name, or created if none exists.
- The imported user is added to each of these groups. This includes **existing OpenProject groups** with the same name. Check for such name collisions before migrating. See the [Pre-Migration checklist](../pre-migration-checklist/) for more details.
- Groups don't get project memberships. They don't give anyone access to the imported projects.

### Project memberships and roles

- The import creates one role, **JiraMember**, with a default permission set. If a role with that name already exists, it is reused unchanged.
- Every imported user who is creator, reporter, assignee, watcher, or author of a comment, attachment or worklog becomes a member of the imported project with the **JiraMember** role. This does not depend on their Jira project role or on whether they can still see the project in Jira. Users who only appear in the change history or in @mentions are imported but don't become members.
- Users who hold a Jira project role but never appear in an imported issue don't become members.
- Jira project roles, permission schemes, the project lead and all other grantees are not migrated.
- Jira's global permissions (for example *Jira Administrators*) can't be read through Jira's REST API and are not migrated.

## External directories

The Jira Migrator does not connect to LDAP, an identity provider or any other directory. Directories are only considered through what they have already provided to Jira and to OpenProject.

### Directories on the Jira side

Jira can get its users and groups from one or more directories (for example the internal directory, LDAP, Active Directory or Crowd). Jira's REST API returns one combined view of all of them, so the migrator treats directory users and groups like Jira's internal ones.

- If the same username exists in several Jira directories, Jira only uses the account from the directory with the highest priority. The migrator imports that account.
- A user's Jira group list includes groups the user belongs to through **nested groups**. The user is added to all of these groups in OpenProject, so nested memberships are flattened. The migrator doesn't create a group hierarchy in OpenProject, since Jira's REST API doesn't say which groups are nested inside which. You can set up subgroups manually after the import.
- Sync your Jira user directories before migrating so that the migrator reads current names and email addresses. See the [Pre-Migration checklist](../pre-migration-checklist/).

### Users and groups from a directory in OpenProject

If OpenProject gets its users and groups from a directory, for example through [LDAP](../../../system-admin-guide/authentication/ldap-connections/), [LDAP group synchronization](../../../system-admin-guide/authentication/ldap-connections/ldap-group-synchronization/), single sign-on or [SCIM provisioning](../../../system-admin-guide/authentication/scim/), the migrator only sees the accounts and groups that already exist in OpenProject at the time of the import:

- **Existing accounts are reused**, matched by email address. Accounts that are only created on a user's first login (LDAP or single sign-on) don't exist yet, so the migrator creates a local account for these users.
- **Accounts created by the migrator are local accounts.** They are not linked to your directory or identity provider. If a Jira username equals an LDAP login, the migrated account takes that login, and the person can't log in through LDAP until an administrator fixes the account. See the [Post-Migration checklist](../post-migration-checklist/).
- **Groups are matched by name.** The migrator adds imported users to existing groups with the same name, including synchronized groups, and creates groups that don't exist yet. Whether your synchronization or identity provider later takes over these groups, and how it handles members added by the migrator, depends on its configuration.

To prepare for this, see the [Pre-Migration checklist](../pre-migration-checklist/#openproject-side-prerequisites).

## Planned changes

The handling of users, groups, roles and permissions is being reworked. See [JIM-146](https://community.openproject.org/projects/JIM/work_packages/JIM-146) for the overview. Planned changes include:

- **Excluding user creation and group creation**, separately, for setups where users or groups are managed outside OpenProject ([JIM-368](https://community.openproject.org/projects/JIM/work_packages/JIM-368)).
- **Mapping Jira project roles to OpenProject roles**, so that each person gets the OpenProject role mapped from their Jira project role instead of JiraMember, and only if they can see the project in Jira ([JIM-97](https://community.openproject.org/projects/JIM/work_packages/JIM-97)).
- **Importing only groups that hold a role in an imported project**, giving groups project memberships, and mapping Jira groups to existing OpenProject groups ([JIM-369](https://community.openproject.org/projects/JIM/work_packages/JIM-369)).
- **A configurable suffix for the logins of users created by the migrator**, to make them easy to identify ([JIM-374](https://community.openproject.org/projects/JIM/work_packages/JIM-374)).
- **Options for issues with a security level and for restricted comments and worklogs** ([JIM-219](https://community.openproject.org/projects/JIM/work_packages/JIM-219), [JIM-335](https://community.openproject.org/projects/JIM/work_packages/JIM-335), [JIM-354](https://community.openproject.org/projects/JIM/work_packages/JIM-354)). These are currently imported without restriction. See the [Pre-Migration checklist](../pre-migration-checklist/) for more details.
