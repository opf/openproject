---
sidebar_navigation:
  title: Organizational checklists
  priority: 920
description: Organizational checklists for a migration from Jira to OpenProject - planning, decisions, acceptance, go-live, rollback and archiving.
keywords: Jira migration checklist, migration planning, acceptance criteria, go-live criteria, rollback plan, archive Jira data
---

# Organizational checklists

These checklists cover the organizational side of a migration from Jira to OpenProject: what needs to be decided, agreed, communicated and accepted. The technical steps in Jira and OpenProject are covered by the [pre-migration checklist](../../jira-migrator/pre-migration-checklist/) and the [post-migration checklist](../../jira-migrator/post-migration-checklist/) of the Jira Migrator.

> [!TIP]
> **Small migrations:** If you only move a few projects with simple workflows and no critical apps, these checklists and the technical checklists are usually sufficient. You do not need the full [migration framework](../).

| Topic                                                                         | Content                                                                                 |
| ----------------------------------------------------------------------------- | --------------------------------------------------------------------------------------- |
| [Planning](#planning)                                                         | Decisions and prerequisites, including data that is not migrated and restricted content |
| [Before the first test migration](#before-the-first-test-migration)           | What must be in place before you start testing                                          |
| [Standard checks after each migration](#standard-checks-after-each-migration) | Minimum checks as a basis for acceptance                                                |
| [Go-live criteria](#go-live-criteria)                                         | Which defects block the cutover and which do not                                        |
| [Before each cutover](#before-each-cutover)                                   | User information, training and acceptance                                               |
| [Backup and rollback plan](#backup-and-rollback-plan)                         | How to return to the previous state if serious problems occur                           |
| [Before Jira is shut down](#before-jira-is-shut-down)                         | How to archive data and keep it accessible                                              |

## Planning

Complete these points before you start with the first test migration. In the migration framework, they belong to [phase 1](../discover/).

- [ ] It is defined which projects are migrated, archived or deleted
- [ ] It is decided how to handle [data that is not migrated](#data-that-is-not-migrated) and [restricted content](#restricted-content)
- [ ] The rules for the data clean-up are agreed, and responsibilities are assigned
- [ ] The inventory of apps, scripts and integrations is complete
- [ ] The required OpenProject edition, number of users and Enterprise add-ons are determined
- [ ] It is clarified whether Confluence is also to be replaced
- [ ] Admin access and REST API access to Jira are available
- [ ] The network connection between Jira and OpenProject is clarified, and the required approvals are requested
- [ ] Data protection and IT security are involved

### Data that is not migrated

The Jira Migrator does not import all Jira data. Go through the list of [data that is not yet migrated](../../jira-migrator/pre-migration-checklist/#what-is-not-yet-migrated) with the business units, and decide for each item that a team relies on:

- **Accept the loss:** the data is not needed in daily work, or access through the [archive](#before-jira-is-shut-down) is sufficient
- **Export separately:** the data is exported from Jira before the migration and stored outside of OpenProject
- **Recreate manually:** the data or configuration is set up again in OpenProject after the migration
- **Use a different tool:** another tool covers this function, for example test management
- **Wait:** the project is migrated later because the feature is planned for the Jira Migrator

If an item would block the migration, contact OpenProject before you decide on the migration.

### Restricted content

The Jira Migrator ignores access restrictions on individual issues, comments and work logs. After the migration, this content is visible to everyone who can see the respective items in the project.

Decide together with data protection and the business units whether to remove or edit the content in Jira first, or to exclude the affected projects from the migration.

## Before the first test migration

- [ ] The decisions on data that is not migrated and on restricted content are implemented for the test projects
- [ ] The approvals for the network connection between Jira and OpenProject are in place
- [ ] The required OpenProject licenses and add-ons are available
- [ ] The data of the test projects is cleaned up according to the agreed rules
- [ ] The technical steps in the [pre-migration checklist](../../jira-migrator/pre-migration-checklist/) are completed

## Standard checks after each migration

Run these checks after every migration, including test migrations and pilots:

- [ ] **Completeness:** compare the number of issues, comments, attachments and users for each project between Jira and OpenProject. Consider content that is deliberately not migrated, such as archived issues.
- [ ] **Links:** check links between issues as well as internal links in descriptions and comments.
- [ ] **Roles and permissions:** compare roles and permissions with the defined target model. Check in particular that content with restricted access in Jira is not visible to more people in OpenProject.
- [ ] **Errors:** create a report of all content that was not migrated, and assess each item.
- [ ] **Random samples:** the business unit checks selected work packages against the original issues in Jira.

> [!IMPORTANT]
> These checks are the basis for acceptance. The [post-migration checklist](../../jira-migrator/post-migration-checklist/) describes the technical checks and follow-up work for the Jira Migrator. Complete both.

## Go-live criteria

Agree before the first production migration which defects block the cutover and which can be fixed afterwards. Without this distinction, acceptance easily turns into a debate about individual defects.

| Category | Definition | Examples | Consequence |
| -------- | ---------- | -------- | ----------- |
| **Showstopper** | The team cannot work productively, data is lost or incorrect, or confidential content is visible to unauthorized people | Missing issues or attachments, users unable to log in, a business-critical workflow that does not work | No cutover until the defect is fixed and checked again |
| **Minor defect** | Work is possible, and a reasonable workaround is available | Formatting errors in descriptions, individual broken links, missing saved filters | Cutover is possible, and the defect is added to the follow-up list |

For acceptance, the following applies:

- The business unit and the migration team classify defects together, based on the agreed criteria
- It is defined in advance who decides in case of disagreement
- Each item on the follow-up list has a responsible person and a due date
- The follow-up list is worked through directly after the cutover
- The number of minor defects that is still acceptable for a cutover is agreed in advance

## Before each cutover

- [ ] The users are informed about the cutover date, how they log in to OpenProject, and whether their login changes
- [ ] The users are trained for their role in OpenProject
- [ ] The migration window is planned based on the import times measured in the test migrations
- [ ] The business unit has accepted the migration based on the [go-live criteria](#go-live-criteria)
- [ ] The [rollback plan](#backup-and-rollback-plan) is ready

## Backup and rollback plan

Before each cutover, make sure that you can return to the previous state if serious problems occur:

- [ ] Current backups of Jira and OpenProject are available, and restoring them has been tested
- [ ] The rollback steps are documented, including how the Jira projects are made writable again
- [ ] It is defined who decides on a rollback, based on which criteria and until when it is possible
- [ ] It is clarified what happens to data that was entered in OpenProject after the cutover. Restoring a full backup also resets projects that were migrated earlier
- [ ] The affected teams know how they will be informed in case of a rollback

> [!IMPORTANT]
> An import with the Jira Migrator can only be reverted until it is approved. Schedule the standard checks, including the random samples by the business unit, before the approval. See the [post-migration checklist](../../jira-migrator/post-migration-checklist/) for what to consider.

## Before Jira is shut down

Data that is not migrated must remain accessible if it is needed later, for example for audits, legal inquiries or questions about past decisions. Clarify the following points with the business units, data protection and IT:

- [ ] Which data is archived, including attachments, comments and history
- [ ] In which format and system the data is stored, so that it can be read and searched without a Jira license
- [ ] Who has access, and how access is requested
- [ ] How long the data is retained, and when it is deleted
- [ ] Who is responsible for operating the archive

Test access to the archive with real examples before you shut down Jira.
