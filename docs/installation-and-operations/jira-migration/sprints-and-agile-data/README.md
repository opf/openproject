---
sidebar_navigation:
  title: Sprints and agile data migration
description: Migration of Jira sprints and agile data to OpenProject during a Jira Data Center migration. Sprint mapping, edge cases, and agile data that is not migrated.
keywords: Jira sprints, Jira Software, Jira agile, sprint migration, OpenProject sprints, backlogs
---

# Sprints and agile data migration from Jira to OpenProject

The Jira Migrator imports Jira sprints as native OpenProject [sprints](../../../user-guide/backlogs-scrum/) and assigns each work package to the sprint its issue is currently in.

Sprints are only imported when your Jira instance and the import's token user meet a few requirements. None of them stops the import when it is missing, the affected sprints are simply left out. Check them before migrating, see [Sprints (Jira Software)](../pre-migration-checklist/#sprints-jira-software) in the Pre-Migration checklist.

## Sprint field mapping

| Jira sprint     | Becomes in OpenProject | What you should know                                         |
| --------------- | ---------------------- | ------------------------------------------------------------ |
| Name            | Name                   | A sprint without a name is called `Sprint <Jira sprint id>`  |
| State           | Status                 | Derived from the activated and complete dates, see [Sprint status](#sprint-status) |
| Start date      | Start date             | -                                                            |
| End date        | Finish date            | An end date before the start date is set to the start date   |
| Activated date  | Started at             | A completed sprint without an activated date is started at its start date, otherwise at its complete date |
| Complete date   | Completed at           | -                                                            |
| Goal            | Sprint goal            | Stored as the goal of the owning project. Goals longer than 500 characters are shortened |
| Board           | **Currently not migrated**       | See [Agile data that is currently not migrated](#agile-data-that-is-currently-not-migrated) |

## Sprint status

OpenProject derives the status of a sprint from when it was started and completed. The importer therefore sets the status from the Jira activated and complete dates, not from the Jira state:

| Jira sprint                                            | Status in OpenProject |
| ------------------------------------------------------ | --------------------- |
| Has a complete date                                    | Completed             |
| Has an activated date, a start date and an end date, but no complete date | Active |
| Anything else                                          | In planning           |

For regular Jira data this matches the state: future sprints are in planning, active sprints are active and closed sprints are completed. When the dates contradict the state, the dates win and a warning is logged for the sprint, for example:

- An active sprint without an activated date is imported as in planning.
- An active sprint without a start or end date is imported as in planning, since an active sprint in OpenProject needs both. Its activated date is not kept.
- A closed sprint without a complete date is imported as active, or as in planning if it also lacks an activated date, a start date or an end date.

## Which sprints are imported

- A sprint is imported when at least one imported issue is in it, or was in it. Sprints without any imported issue, for example empty future sprints, are not imported.
- Each work package gets the sprint its issue is currently in: the open (future or active) sprint if there is one, otherwise the sprint that was completed last. Earlier sprints of an issue remain visible in the imported change history only.
- Kanban boards have no sprints, so they add nothing.

## Sprints that span several projects

A Jira board can show issues of several projects, so a sprint can contain issues of several imported projects. In OpenProject, every sprint belongs to exactly one project:

- The sprint belongs to the project with the most issues in it. On a tie, it belongs to the project whose Jira key comes first alphabetically.
- Work packages of the other projects keep their sprint, and the sprint appears in those projects because their work packages are in it. Sprint sharing is not set up by the import.
- If these projects are imported in separate runs, the first run creates the sprint and later runs reuse it: their work packages are assigned to the existing sprint, which keeps its project, name, dates and goal. Reuse works as long as the sprint still exists in OpenProject and the Jira connection uses the same URL. To recognize a sprint, the importer stores its origin with the sprint: source, Jira sprint ID, Jira base URL and a link to the sprint report in Jira.
- If the last work package of such a project is removed from the sprint, the sprint is no longer available in that project. Set up [sprint sharing](../../../user-guide/projects/project-settings/backlogs-settings/#sharing-sprints) (Enterprise add-on) if these projects should keep planning in shared sprints.

## Several active sprints in one project

Jira allows one active sprint per board, so a project covered by several boards can have several active sprints. OpenProject allows this only when [multiple active sprints](../../../user-guide/projects/project-settings/backlogs-settings/#multiple-active-sprints) is enabled for the project. The import enables it on every project that ends up with more than one active sprint, also on the Community edition, and logs a warning. Enabling the setting again later requires the Enterprise add-on. While it is enabled, the project's sprint sharing cannot be changed, and it can only be disabled once at most one sprint of the project is active.

## Backlogs module and role permissions

- The **Backlogs** module is enabled in every project that owns or shows an imported sprint, or has work packages with imported story points.
- The `JiraMember` role created by the import can view sprints, backlogs and boards. It cannot move work packages between sprints, because that also requires permission to edit work packages. Grant those permissions to the role, or use another role, where members should plan sprints.
- If a `JiraMember` role already exists from an earlier import, it is reused unchanged and does not get the sprint permissions. Add **View sprints** and **View boards** to it manually.

See the [Post-Migration checklist](../post-migration-checklist/) for the follow-up steps.

## Story points

- The Jira field named "Story Points" is imported into the native story points field of the work package.
- Story points in OpenProject are whole numbers from 0 to 9,999. Values outside this range are not imported and fractions are rounded up.
- Story points are only shown in projects with the **Backlogs** module enabled. The import enables it in every project with imported story points.

## Reverting an import with sprints

- Reverting the import deletes the sprints it created together with the imported projects.
- A sprint reused from an earlier import stays, only the work packages of the reverted projects leave it.
- If a later import still uses a sprint of the reverted import, the sprint moves to the project with most of its remaining work packages instead of being deleted.

## Agile data that is currently not migrated

The migrator imports sprints and the current sprint of each issue. Everything else around Jira Software boards and planning is not migrated for now:

- **Boards**: Scrum and Kanban boards with their filters, columns, column constraints (WIP limits), swimlanes, quick filters, card layout and estimation settings. Recreate them with OpenProject's [Backlogs](../../../user-guide/backlogs-scrum/) or [Agile boards](../../../user-guide/agile-boards/) (planned: [JIM-106](https://community.openproject.org/projects/JIM/work_packages/JIM-106)).
- **Backlog order**: the Jira rank of issues is not migrated, so backlogs and sprints in OpenProject do not show Jira's order.
- **Sprint history**: only the current sprint of an issue is assigned. Earlier sprints, and work moved between sprints, are visible in the imported change history only.
- **Sprints without imported issues**, for example empty future sprints.
- **Time of day of sprint dates**: the planned start and end become dates without a time. When the sprint was actually started and completed is kept with the time.
- **Reports**: sprint reports, burndown, burnup, velocity and control charts, cumulative flow diagrams.
- **Epics**: Epic Link, Epic Name, Epic Status and Epic Color. Epic issues themselves are imported as work packages of the type "Epic", but their issues are not linked to them.
- **Advanced Roadmaps data**: Parent Link, Target start, Target end, Original story points, plans, teams and releases of plans.
