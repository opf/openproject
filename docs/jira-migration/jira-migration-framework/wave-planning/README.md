---
sidebar_navigation:
  title: Wave planning
  priority: 950
description: Plan migration waves from Jira to OpenProject with a matrix of feature parity and project complexity, and with dependency clusters.
keywords: Jira migration framework, wave planning, migration waves, feature parity, project complexity, dependency clusters
---

# Wave planning

Wave planning combines two views. The matrix shows *when* an individual project is ready for migration. The dependency clusters show *which projects* need to migrate *together*.

| Topic                                                                                                               | Content                                                |
| ------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------ |
| [The matrix: feature parity and project complexity](#the-matrix-feature-parity-and-project-complexity)              | Which projects are migrated early, and which late      |
| [Rating the axes](#rating-the-axes)                                                                                 | How to rate feature parity and complexity consistently |
| [Dependency clusters](#dependency-clusters)                                                                         | Which projects need to be migrated together            |
| [Waves and import runs](#waves-and-import-runs)                                                                     | How waves relate to import runs in the Jira Migrator   |
| [Buffers between waves](#buffers-between-waves)                                                                     | How to prevent delays from affecting the next wave     |
| [How the matrix and classification complement each other](#how-the-matrix-and-classification-complement-each-other) | How the quadrant and the migration path relate         |

## The matrix: feature parity and project complexity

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
    "Edge-case pilot": [0.13, 0.35]
```

The points show the typical position of the three [pilots](../design/#pilots).

| Quadrant | Description | Waves | Typical path |
| -------- | ----------- | ----- | ------------ |
| **Quick wins** | High parity, low complexity. These projects show early success, and build trust and routine in the migration team. | Early | Relocate |
| **Predictable large projects** | High parity, high complexity. OpenProject covers the requirements. The challenge lies in scope and coordination. | Middle | Relocate or Remodel |
| **Rethink** | Low parity, low complexity. Small projects that depend on features which OpenProject solves differently. | Early to middle | Rebuild or Restart |
| **Critical cases** | Low parity, high complexity. These projects need time for decisions on gaps (workaround, roadmap, replacement tool). | Late | Remodel, Rebuild or Replace |

The typical paths are explained in the [project classification](../project-classification/).

## Rating the axes

To ensure that customers and partners rate projects consistently, both axes are rated from 1 to 5 points based on defined criteria:

- **Feature parity:** share of the Jira features, apps and configurations actually in use that OpenProject covers out of the box or through configuration. Critical gaps, such as an app that a team cannot work without, limit the rating regardless of this share.
- **Project complexity:** data volume (issues, attachments), configuration (custom fields, workflows, issue types), integrations and scripts, number of users and teams involved, and business criticality.

Optionally, you can show the number of users as the size of the project points. This makes visible where the change management effort lies.

## Dependency clusters

The matrix looks at each project individually and does not show dependencies. Projects that share reports or are closely linked are therefore grouped into clusters and migrated in the same wave where possible. If the projects in a cluster are in different quadrants, the most difficult project usually determines the timing for the entire cluster.

See [cross-project use cases](../cross-project-use-cases/) for how to identify these dependencies.

## Waves and import runs

A wave is an organizational unit: the teams that switch to OpenProject together. An import run is a technical unit in the Jira Migrator. A wave can consist of one or more import runs.

Technical dependencies can influence which projects belong in the same wave, for example custom fields that are shared by several projects. Consider the notes on [splitting the migration into several import runs](../../jira-migrator/pre-migration-checklist/#splitting-the-migration-into-several-import-runs) when you form the clusters. Waves also allow you to increase the number of OpenProject users step by step.

## Buffers between waves

Plan a [buffer](../#plan-buffers) between the waves, so that rework from one wave does not delay the next. If a wave ends without problems, use the time for lessons learned and not to bring the next wave forward.

## How the matrix and classification complement each other

The quadrant suggests a likely migration path but does not decide it. For example, a quick win can still be a Restart if the history is not needed.

The matrix is roughly filled in during [Discover](../discover/), finalized in [Design](../design/) and updated after each wave in [Deliver](../deliver/), because closed gaps or new findings can move projects.
