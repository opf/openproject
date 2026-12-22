---
sidebar_navigation:
  title: Project classification
  priority: 960
description: Classify your Jira projects on two levels to decide whether and how each project is migrated to OpenProject.
keywords: Jira migration framework, project classification, relocate, remodel, rebuild, restart, archive Jira projects
---

# Project classification

Projects are classified on two levels. Level 1 answers *whether* a project moves to OpenProject. Level 2 answers *how* the projects to be migrated are moved. It therefore determines effort, wave planning and staffing needs.

| Topic                                                                         | Content                                                            |
| ----------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| [Involve the business units](#involve-the-business-units)                     | Why each project is discussed with the responsible business unit   |
| [Level 1: What happens to the project?](#level-1-what-happens-to-the-project) | Migrate, archive, delete or replace                                |
| [Level 2: How is it migrated?](#level-2-how-is-it-migrated)                   | Relocate, remodel, rebuild or restart, including decision criteria |
| [Archive legacy data](#archive-legacy-data)                                   | How to handle data that is not migrated                            |
| [Classification in each phase](#classification-in-each-phase)                 | What is classified when                                            |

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

## Involve the business units

Discuss the classification of each project in detail with the responsible business unit. The migration team can prepare a proposal based on the technical assessment, but only the business unit knows which data is still needed, which obligations apply and how the team wants to work in the future. Record the decision and who made it, especially for projects that are archived or deleted.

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
| **Remodel**<br>Adapt | Data is migrated, and the configuration is adapted to the target model | Complete | Harmonized (types, workflows, fields) | Projects that have grown over time with many custom fields and workflows | Medium |
| **Rebuild**<br>Set up anew | New setup in OpenProject, for example from a template, with only selected data migrated | Selective (for example open issues) | Redesigned | Processes are to change fundamentally | High |
| **Restart**<br>Start fresh | New start without data migration, with Jira data archived | None (history archived) | New, usually from a template | History is not needed | Low to medium |

### Decision criteria for level 2

- Gap between the Jira configuration and the target model in OpenProject
- Value of historical data for daily work
- Retention and compliance requirements
- Desire for process change
- Dependency on apps or scripts

## Archive legacy data

Data that is not migrated must remain accessible if it is needed later. This applies to archived projects as well as to the history of projects with the paths Rebuild and Restart. The checklist [before Jira is shut down](../checklists/#before-jira-is-shut-down) contains the points to clarify.

## Classification in each phase

- **[Discover](../discover/):** Level 1 is fully defined. Projects to be migrated receive an initial level 2 assessment as a basis for budget and schedule.
- **[Design](../design/):** Level 2 is finalized for each project and feeds directly into the implementation plan.
- **[Deliver](../deliver/):** Each wave follows the defined path. Lessons learned refine the effort estimates for each category.

> [!TIP]
> **For partners:** With standard effort ranges for each level 2 category, you can estimate a project portfolio quickly and consistently. The classification becomes a common language for quotes.
