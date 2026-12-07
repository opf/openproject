---
sidebar_navigation:
  title: Users, groups, roles and permissions
description: How the Jira Migrator handles users, groups, project memberships, roles and permissions, and what to consider when users and groups come from an external directory such as LDAP or SCIM.
keywords: Jira migration, users, groups, roles, permissions, permission schemes, LDAP, SCIM, external directory
---

# Users, groups, roles and permissions in a Jira migration

This page explains how the Jira Migrator handles users, groups, project memberships, roles and permissions, and what to consider if your users and groups are managed in an external directory such as LDAP or an identity provider with SCIM.

For the field-by-field mapping of user and group data (names, email addresses, usernames, account status, collision handling), see [Users & groups in the field mapping reference](../field-mapping/#users--groups).

> [!NOTE]
> The handling of users, groups and roles is being reworked. This page describes the current behavior. See [Planned changes](#planned-changes) for what is coming.

## How permissions work in Jira and OpenProject

Jira and OpenProject use different permission models, so there is no one-to-one mapping between them.

**In Jira:**

- A **permission scheme** grants each project permission (for example *Browse Projects* or *Edit Issues*) to grantees: project roles, groups, single users, the project lead, everyone with application access, anyone, the reporter, the current assignee, or the values of user and group custom fields.
- Each project uses exactly one permission scheme, and several projects can share one.
- **Project roles** (for example *Developers*) are defined once for the whole instance, but their members are set per project under **Project settings → Users and roles**. The same role can have different permissions in projects that use different permission schemes, and different members in projects that share a scheme.
- **Issue security levels** restrict who can see individual issues. **Comments and worklogs** can be restricted to a single group or project role.

**In OpenProject:**

- A [role](../../../system-admin-guide/users-permissions/roles-permissions/) is a set of permissions, defined once for the whole instance. It means the same in every project.
- A project **membership** gives a user or [group](../../../system-admin-guide/users-permissions/groups/) one or more roles in one project. Group members get the group's roles.
- There are no permission schemes. Administrators and global roles cover instance-wide permissions.

## What the Jira Migrator does today

### Users

- **Only involved users are imported.** A Jira user is imported if they appear in an imported issue, for example as creator, reporter, assignee, watcher, author of a comment, attachment or worklog, in the change history, or as an @mention. The migrator does not import your whole Jira user directory, and users who hold a project role but never appear in an imported issue are not imported.
- **Existing accounts are reused.** A Jira user is matched to an existing OpenProject user by email address. Users are not matched by login, even if Jira and OpenProject use the same usernames. If no account matches, a new local account is created.
- **New accounts are locked until you approve the import.** On approval, only accounts that are active in Jira are unlocked. Users who are disabled in Jira stay locked, so they keep their name on their work but don't count towards your Enterprise license. Reused accounts are never changed.
- **Users that Jira cannot return** (for example accounts deleted from Jira) are replaced by OpenProject's **Deleted user** in the imported data.
- **Passwords are not migrated.** New accounts get a random password and need a password reset or invitation after the import.

For how names, email addresses and usernames are mapped, and how email and username collisions are resolved, see [Users & groups in the field mapping reference](../field-mapping/#users--groups).

### Groups

- For every imported user, the migrator takes **all Jira groups the user belongs to**, not only groups that are relevant to the imported projects. Each group is matched to an existing OpenProject group with the same name, or created if none exists.
- The imported user is added to each of these groups. This includes **existing OpenProject groups** with the same name, even if they have nothing to do with Jira. Check for such name collisions before migrating, see the [Pre-Migration checklist](../pre-migration-checklist/).
- Groups don't get project memberships. They don't give anyone access to the imported projects.

### Project memberships and roles

- The import creates one role, **JiraMember**, with these permissions: view and add work packages, add comments and attachments, be assigned to work packages, view time entries, view sprints and view boards. If a role with that name already exists, it is reused unchanged.
- **Every imported user who appears in a project's issues** becomes a member of the imported project with the **JiraMember** role. This does not depend on their Jira project role or on whether they can still see the project in Jira.
- Users who hold a Jira project role but never appear in an imported issue don't become members.
- Jira project roles, permission schemes, the project lead and all other grantees are not migrated. Set up roles and memberships in OpenProject after the import as needed.
- Jira's global permissions (for example *Jira Administrators*) can't be read through Jira's REST API. Set up OpenProject administrators manually.

### Restricted content

The Jira Migrator does not carry over Jira's access restrictions on individual items. Issues with a security level, comments restricted to a role or group, and worklogs restricted to a role or group are imported without restriction. After the import, they are visible to everyone in the project who can see work packages, comments or time entries, including all users with the **JiraMember** role. Check whether you use these restrictions before migrating, see the [Pre-Migration checklist](../pre-migration-checklist/).

## External directories

The Jira Migrator does not connect to LDAP, an identity provider or any other directory. It reads users and groups from Jira through Jira's REST API, and matches them to what already exists in OpenProject: users by email address, groups by name. Directories are only considered through what they have already provided to Jira and to OpenProject.

### Directories on the Jira side

Jira can get its users and groups from one or more directories (for example the internal directory, LDAP, Active Directory or Crowd). Jira's REST API returns one combined view of all of them, so the migrator treats directory users and groups like Jira's internal ones.

- If the same username exists in several Jira directories, Jira only uses the account from the directory with the highest priority. The migrator imports that account.
- A user's Jira group list includes groups the user belongs to through **nested groups**. The user is added to all of these groups in OpenProject, so nested memberships are flattened. OpenProject groups cannot contain other groups.
- Sync your Jira user directories before migrating, so that the migrator reads current names and email addresses. See the [Pre-Migration checklist](../pre-migration-checklist/).

### Users and groups from LDAP in OpenProject

If OpenProject authenticates users against LDAP:

- **Accounts created by the migrator are local accounts.** They are not linked to your LDAP connection and can't log in through LDAP. If a Jira username equals an LDAP login, the migrated account takes that login, and the person's LDAP login fails until an administrator fixes the account. See the [Post-Migration checklist](../post-migration-checklist/).
- **Accounts that already exist in OpenProject are reused**, matched by email address. If LDAP users exist in OpenProject before the import, for example through [LDAP group synchronization](../../../system-admin-guide/authentication/ldap-connections/ldap-group-synchronization/) with user creation enabled, the migrator links the Jira data to them instead of creating local accounts. Users who are only created on their first LDAP login don't exist yet at the time of the import.

The same applies to single sign-on (OpenID Connect or SAML): if accounts are only created on a user's first login, users who haven't logged in yet don't exist at the time of the import. The migrator then creates a local account for them, which isn't linked to your identity provider. Provision these users in advance, for example through LDAP group synchronization or SCIM.

If you use [LDAP group synchronization](../../../system-admin-guide/authentication/ldap-connections/ldap-group-synchronization/):

- **Group names are unique.** OpenProject doesn't allow two groups with the same name. A synchronization filter that finds an LDAP group takes over an existing OpenProject group with that name, including a group created by the migrator, instead of creating a second one. A manually configured synchronized group can be linked to any existing group.
- **The synchronization only removes members it added itself.** Users that the migrator added to a synchronized group stay in it, even if they are not in the LDAP group, until they are removed manually.
- **The synchronization matches users by login.** An account created by the migrator only counts as the same person if its login equals the LDAP login. Accounts whose login was changed during the import to resolve a collision (for example `name+JIRAKEY`) are not recognized.
- **Nested LDAP groups are not supported** by the LDAP group synchronization. Synchronized groups only contain direct members. Support is requested in [OP-7450](https://community.openproject.org/projects/OP/work_packages/OP-7450).

### Users and groups from SCIM in OpenProject

With [SCIM provisioning](../../../system-admin-guide/authentication/scim/) (Enterprise add-on), your identity provider creates and updates users and groups in OpenProject.

- **Group names are unique.** If your identity provider tries to create a group whose name already exists, for example a group created by the migrator, OpenProject rejects it. Whether the existing group is used instead depends on your identity provider: many providers first search for an existing group and then manage it.
- **Members can be replaced.** Depending on how your identity provider sends updates, members it doesn't know about may be removed from a group it manages, including users added by the migrator.
- **Users are matched the same way.** Your identity provider needs to find accounts created by the migrator by email address or login. Otherwise, creating them fails because they already exist.
- **Nested groups are not supported.** OpenProject rejects groups that contain other groups through SCIM.

### Recommendations

- **Provision users and groups from your directory into OpenProject before you migrate**, through LDAP user and group synchronization or SCIM. The migrator then reuses the existing accounts and groups instead of creating local ones.
- **Use the same usernames in Jira and in your directory**, if possible. LDAP group synchronization matches users by login.
- **Check group names.** The migrator adds imported users to existing groups with the same name as their Jira groups, including synchronized groups. If that's not what you want, rename the groups on one side before migrating.

## Planned changes

The handling of users, groups, roles and permissions is being reworked. See [JIM-146](https://community.openproject.org/projects/JIM/work_packages/JIM-146) for the overview. Planned changes include:

- **Excluding user creation and group creation**, separately, for setups where users or groups are managed outside OpenProject ([JIM-368](https://community.openproject.org/projects/JIM/work_packages/JIM-368)).
- **Mapping Jira project roles to OpenProject roles**, with memberships based on each project's **Users and roles** and only for people who can see the project in Jira ([JIM-97](https://community.openproject.org/projects/JIM/work_packages/JIM-97)).
- **Importing only groups that hold a role in an imported project**, giving groups project memberships, and mapping Jira groups to existing OpenProject groups ([JIM-369](https://community.openproject.org/projects/JIM/work_packages/JIM-369)).
- **A configurable suffix for the logins of users created by the migrator**, to make them easy to identify ([JIM-374](https://community.openproject.org/projects/JIM/work_packages/JIM-374)).
- **Options for issues with a security level** ([JIM-219](https://community.openproject.org/projects/JIM/work_packages/JIM-219)), **restricted comments** ([JIM-335](https://community.openproject.org/projects/JIM/work_packages/JIM-335)) and **restricted worklogs** ([JIM-354](https://community.openproject.org/projects/JIM/work_packages/JIM-354)), so that restricted content is no longer imported without restriction.
