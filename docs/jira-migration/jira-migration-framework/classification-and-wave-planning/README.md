---
sidebar_navigation:
  title: Project classification and wave planning
  priority: 960
description: Decide whether, how and when each Jira project is migrated to OpenProject, with a two-level classification, a matrix and dependency clusters.
keywords: Jira migration framework, project classification, relocate, remodel, rebuild, restart, wave planning, migration waves, feature parity, dependency clusters
---

# Project classification and wave planning

For each project, three questions need to be answered: *whether* it moves to OpenProject, *how* it is migrated, and *when*. The two-level project classification answers the first two questions. Wave planning answers the third. Together, they determine effort, schedule and staffing needs.

| Topic                                                                         | Content                                                            |
| ----------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| [Level 1: What happens to the project?](#level-1-what-happens-to-the-project) | Migrate, archive, delete or replace                                |
| [Level 2: How is it migrated?](#level-2-how-is-it-migrated)                   | Relocate, remodel, rebuild or restart, including decision criteria |
| [Wave planning: When is it migrated?](#wave-planning-when-is-it-migrated)     | Matrix, dependency clusters, import runs and buffers               |
| [Approach in each phase](#approach-in-each-phase)                             | What is classified and planned when                                |
| [Archive legacy data](#archive-legacy-data)                                   | How to handle data that is not migrated                            |

```mermaid
%%{init: {'theme':'base', 'themeVariables': {'lineColor':'#3270DB', 'textColor':'#0E2045', 'edgeLabelBackground':'#E7EEFC'}}}%%
flowchart TB
    L1{{"Level 1: What happens to the project?"}}
    M["<b>Migrate</b><br/>Continue in OpenProject"]
    A["<b>Archive</b><br/>Retain, do not migrate"]
    D["<b>Delete</b><br/>No longer needed"]
    R["<b>Replace</b><br/>Different tool"]
    L2{{"Level 2: How is it migrated?"}}
    P1["<b>Relocate</b><br/>Carry over"]
    P2["<b>Remodel</b><br/>Adapt"]
    P3["<b>Rebuild</b><br/>Set up anew"]
    P4["<b>Restart</b><br/>Start fresh"]

    L1 --> M & A & D & R
    M --> L2
    L2 --> P1 & P2 & P3 & P4

    classDef primary fill:#0F41B5,stroke:#0F41B5,stroke-width:1px,color:#FFFFFF;
    classDef light fill:#E7EEFC,stroke:#0F41B5,stroke-width:1px,color:#0F41B5;
    classDef navy fill:#0E2045,stroke:#0E2045,stroke-width:1px,color:#FFFFFF;

    class M primary
    class A,D,R,P1,P2,P3,P4 light
    class L1,L2 navy
```

> [!TIP]
> **Involve the business units:** Discuss the classification of each project in detail with the responsible business unit. The migration team can prepare a proposal based on the technical assessment, but only the business unit knows which data is still needed, which obligations apply and how the team wants to work in the future. Record the decision and who made it, especially for projects that are archived or deleted.

## Level 1: What happens to the project?

| Category | Meaning | Typical case |
| -------- | ------- | ------------ |
| **Migrate** | The project is continued in OpenProject | Active projects, ongoing work |
| **Archive** | The data is retained but not migrated | Completed projects, retention obligations |
| **Delete** | The data is no longer needed | Test, sandbox and duplicate projects |
| **Replace** | The use case is covered by a different tool | Use cases that OpenProject does not cover |

## Level 2: How is it migrated?

The four migration paths are ordered by the degree of change to data and configuration, from low to high.

| Category | Approach | Data | Configuration | Typical case | Effort |
| -------- | -------- | ---- | ------------- | ------------ | ------ |
| **Relocate**<br>Carry over | One-to-one migration with standard mapping | Complete | Largely carried over | Projects close to the standard with simple workflows | Low |
| **Remodel**<br>Adapt | Data is migrated, and the content is cleaned up and reorganized | Complete | Workflows remain or are simplified, and the organization of the content changes (hierarchies, types, fields) | Projects that never really fit Jira but fit OpenProject well, for example classic project management. Projects that have grown over time with many custom fields and workflows | Medium |
| **Rebuild**<br>Set up anew | New setup in OpenProject, for example from a template, with only selected data migrated | Selective (for example open issues) | Redesigned, everything can change, including workflows | Processes are to change fundamentally | High |
| **Restart**<br>Start fresh | New start without data migration, with Jira data archived | None (history archived) | New, usually from a template | History is not needed | Low to medium |

### Remodel: Use the strengths of OpenProject

Remodel includes cleaning up configurations that have grown over time, but it can achieve more. A core case is projects that were managed in Jira although it was never a good fit for them, for example classic project management. The workflows of the team remain or are simplified, and the content is organized in a way that suits the project:

- **Hierarchies:** rework the structure completely, for example with [portfolios, programs and projects](../../../user-guide/portfolios/), phases, milestones and [work package hierarchies](../../../user-guide/work-packages/work-package-relations-hierarchies/)
- **Scheduling:** plan with [Gantt charts](../../../user-guide/gantt-chart/) and dependencies instead of working around missing features with apps
- **Project reporting:** report directly in OpenProject, for example with the [project status](../../../user-guide/projects/project-status/) and key project information on the [project home](../../../user-guide/projects/project-home/) page

> [!TIP]
> **Remodel or Rebuild?** With Remodel, the team keeps its existing issues and its workflows, which are simplified where useful. Only the organization of the content changes. With Rebuild, everything can change: workflows, structure and configuration are designed from scratch, and only selected data is migrated.

### Decision criteria for level 2

- Gap between the Jira configuration and the target model in OpenProject
- Value of historical data for daily work
- Retention and compliance requirements
- Desire for process change
- Fit of the way of working: does OpenProject support it better than Jira did?
- Dependency on apps or scripts

## Wave planning: When is it migrated?

Wave planning combines two views. The matrix shows *when* an individual project is ready for migration. The dependency clusters show *which projects* need to migrate *together*.

### The matrix: feature parity and project complexity

```mermaid
%%{init: {'theme':'base', 'themeVariables': {'quadrant1Fill':'#CFDDF8', 'quadrant2Fill':'#D5EFDC', 'quadrant3Fill':'#E7EEFC', 'quadrant4Fill':'#9DB8F0', 'quadrant1TextFill':'#0E2045', 'quadrant2TextFill':'#0E2045', 'quadrant3TextFill':'#0E2045', 'quadrant4TextFill':'#0E2045', 'quadrantPointFill':'#0F41B5', 'quadrantPointTextFill':'#0F41B5', 'quadrantXAxisTextFill':'#3270DB', 'quadrantYAxisTextFill':'#3270DB', 'quadrantInternalBorderStrokeFill':'#3270DB', 'quadrantExternalBorderStrokeFill':'#3270DB'}}}%%
quadrantChart
    x-axis "Low project complexity" --> "High project complexity"
    y-axis "Low feature parity" --> "High feature parity"
    quadrant-1 "Predictable large projects"
    quadrant-2 "Quick wins"
    quadrant-3 "Rethink"
    quadrant-4 "Critical cases"
    "Showcase pilot": [0.13, 0.85]
    "Reference pilot": [0.61, 0.62]
```

The points show the typical position of the [showcase pilot and the reference pilot](../design/#pilots). The cluster pilot covers several linked projects and is not assigned to a specific quadrant.

| Quadrant | Description | Waves | Typical path (level 2) |
| -------- | ----------- | ----- | ---------------------- |
| **Quick wins** | High parity, low complexity. These projects show early success, and build trust and routine in the migration team. | Early | Relocate |
| **Predictable large projects** | High parity, high complexity. OpenProject covers the requirements. The challenge lies in scope and coordination. | Middle | Relocate or Remodel |
| **Rethink** | Low parity, low complexity. Small projects that depend on features which OpenProject solves differently. | Early to middle | Rebuild or Restart |
| **Critical cases** | Low parity, high complexity. These projects need time for decisions on gaps, for example a workaround or a planned feature. If a critical gap cannot be closed, the level 1 decision changes from Migrate to Replace. | Late | Rebuild or Restart |

Feature parity mainly determines the path: with high parity, the team can keep its way of working, and with low parity, it needs to change. Project complexity mainly determines the timing and the effort.

The quadrant suggests a likely [migration path](#level-2-how-is-it-migrated) but does not decide it. For example, a quick win can still be a Restart if the history is not needed, and a critical case can be a Remodel if a workaround closes the gap.

### Rating the axes

To ensure that all projects are rated consistently, both axes are rated from 1 to 5 points based on defined criteria:

- **Feature parity:** share of the Jira features, apps and configurations actually in use that OpenProject covers out of the box or through configuration. Critical gaps, such as an app that a team cannot work without, limit the rating regardless of this share.
- **Project complexity:** data volume (issues, attachments), configuration (custom fields, workflows, issue types), integrations and scripts, number of users and teams involved, and business criticality.

Optionally, you can show the number of users as the size of the project points. This makes visible where the change management effort lies.

### Dependency clusters

The matrix looks at each project individually and does not show dependencies. Projects that share reports or are closely linked are therefore grouped into clusters and migrated in the same wave where possible. If the projects in a cluster are in different quadrants, the most difficult project usually determines the timing for the entire cluster. The [cluster pilot](../design/#cluster-pilot) tests this logic in phase 2 with a real example.

See [cross-project use cases](../cross-project-use-cases/) for how to identify these dependencies.

### Waves and import runs

A wave is an organizational unit: the teams that switch to OpenProject together. An import run is a technical unit in the Jira Migrator. A wave can consist of one or more import runs.

Technical dependencies can influence which projects belong in the same wave, for example custom fields that are shared by several projects. Consider the notes on [splitting the migration into several import runs](../../jira-migrator/pre-migration-checklist/#splitting-the-migration-into-several-import-runs) when you form the clusters. Waves also allow you to increase the number of OpenProject users step by step, because an import run only activates its new users when it is approved.

### Buffers between waves

Plan a [buffer](../#plan-buffers) between the waves, so that rework from one wave does not delay the next. If a wave ends without problems, use the time for lessons learned and not to bring the next wave forward.

## Approach in each phase

| Phase | Classification | Wave planning |
| ----- | -------------- | ------------- |
| **[Discover](../discover/)** | Level 1 is fully defined. Projects to be migrated receive an initial level 2 assessment as a basis for budget and schedule. | The matrix is roughly filled in. |
| **[Design](../design/)** | Level 2 is finalized for each project and feeds directly into the implementation plan. | The matrix is finalized, and the wave plan is created. |
| **[Deliver](../deliver/)** | Each wave follows the defined path. Lessons learned refine the effort estimates for each category. | The matrix is updated after each wave, because closed gaps or new findings can move projects. |

> [!TIP]
> **Effort estimate:** Define standard effort ranges for each level 2 category. This allows you to estimate your entire project portfolio quickly and consistently.

## Archive legacy data

Data that is not migrated must remain accessible if it is needed later. This applies to archived projects as well as to the history of projects with the paths Rebuild and Restart. The checklist [before Jira is shut down](../checklists/#before-jira-is-shut-down) contains the points to clarify.
