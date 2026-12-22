---
sidebar_navigation:
  title: Jira migration framework
  priority: 900
description: The OpenProject migration framework is a structured approach for moving from Jira Data Center to OpenProject in three phases - Discover, Design and Deliver.
keywords: Jira migration framework, Jira Data Center migration, migration phases, Discover Design Deliver, migration planning, Jira end of life
---

# Jira migration framework

Atlassian has announced the [end of life of its Data Center products](https://www.atlassian.com/licensing/data-center-end-of-life). On March 28, 2029, licenses for Jira Data Center and the associated Marketplace apps expire, and the systems become read-only. Existing customers can only purchase new licenses and expansions until March 30, 2028. Many organizations therefore need to decide where to move.

Moving to OpenProject involves more than migrating data. Teams change the way they work, workflows need to be mapped, and configurations, apps and reports that have grown over the years need to be reviewed. The OpenProject migration framework provides a structured, proven approach for this transition.

The framework divides the migration into three phases: **Discover** (analyze and decide), **Design** (plan and validate) and **Deliver** (migrate and hand over). Each phase ends with a formal decision point. Project classification and wave planning determine whether, how and when each project is migrated. Cross-project use cases such as reporting are a separate workstream that runs alongside all three phases.

As a guideline, a migration takes about one to two years, including buffers. To replace Jira Data Center before the licenses expire, start in early 2027, or as soon as possible for large Jira environments.

> [!TIP]
> **Small migrations:** If you only move a few projects with simple workflows and no critical apps, you usually do not need the full framework. Use the [organizational checklists](./checklists/) together with the technical checklists of the Jira Migrator.

| Topic                                           | Content                                                        |
| ----------------------------------------------- | -------------------------------------------------------------- |
| [The three phases](#the-three-phases)           | How the phases build on each other, and what each one delivers |
| [Timeline](#timeline)                           | How long a migration takes, and how to plan buffers            |
| [Across all phases](#across-all-phases)         | Classification, wave planning and cross-project use cases      |
| [Guiding principles](#guiding-principles)       | The principles behind the framework                            |
| [Get support](#get-support)                     | Consulting and partners                                        |
| [Related documentation](#related-documentation) | Checklists, Jira Migrator and FAQ                              |

## The three phases

The phases build on each other. Discover creates a sound basis for decision-making. Design turns it into a complete implementation plan that has been validated in pilots. Deliver executes this plan in waves and moves OpenProject into regular operation.

```mermaid
%%{init: {'theme':'base', 'flowchart': {'padding':6, 'nodeSpacing':30, 'rankSpacing':30}, 'themeVariables': {'lineColor':'#3270DB', 'textColor':'#0E2045', 'edgeLabelBackground':'#E7EEFC'}}}%%
flowchart LR
    P1["<div style='width:112px;height:72px;padding-top:0px'><b>1. Discover</b><br/>Analyze<br/>and decide</div>"]
    G1{{"<div style='width:88px;height:63px;padding-top:15px'>Go/no-go<br/>decision</div>"}}
    P2["<div style='width:112px;height:72px;padding-top:0px'><b>2. Design</b><br/>Plan and<br/>validate</div>"]
    G2{{"<div style='width:88px;height:63px;padding-top:15px'>Plan<br/>approval</div>"}}
    P3["<div style='width:112px;height:72px;padding-top:0px'><b>3. Deliver</b><br/>Migrate and<br/>hand over</div>"]
    G3{{"<div style='width:88px;height:63px;padding-top:15px'>Project<br/>acceptance</div>"}}

    P1 --> G1 --> P2 --> G2 --> P3 --> G3

    classDef discover fill:#3270DB,stroke:#3270DB,stroke-width:1px,color:#FFFFFF;
    classDef design fill:#0F41B5,stroke:#0F41B5,stroke-width:1px,color:#FFFFFF;
    classDef deliver fill:#0E2045,stroke:#0E2045,stroke-width:1px,color:#FFFFFF;
    classDef gate fill:#1F883D,stroke:#1F883D,stroke-width:1px,color:#FFFFFF;

    class P1 discover
    class P2 design
    class P3 deliver
    class G1,G2,G3 gate
```

| Phase | Key question | Main result | Phase completion |
| ----- | ------------ | ----------- | ---------------- |
| [1. Discover](./discover/)<br>Analyze and decide | What do we have, what do we need, and is the move worthwhile? | Basis for decision-making, including classification, high-level target architecture and outline plan | Go/no-go decision |
| [2. Design](./design/)<br>Plan and validate | How exactly do we implement the migration, and does it work in practice? | Implementation plan for phase 3, validated in [three pilots](./design/#pilots), and infrastructure that is ready for operation | Approval of the implementation plan |
| [3. Deliver](./deliver/)<br>Migrate and hand over | How do we bring all teams safely into regular operation? | Migrated and enabled organization, with Jira shut down | Formal project acceptance |

## Timeline

With buffers, a migration takes about one to two years in total, depending on the size and complexity of your Jira environment. The following diagram shows how the phases relate to each other in length:

```mermaid
%%{init: {'theme':'base'}}%%
block-beta
    columns 20
    P1["<span style='color:#FFFFFF'>Phase 1<br/>Discover</span>"]:2
    B1["Buffer"]:1
    P2["<span style='color:#FFFFFF'>Phase 2<br/>Design</span>"]:4
    B2["Buffer"]:1
    P3["<span style='color:#FFFFFF'>Phase 3<br/>Deliver</span>"]:12
    X["Cross-project use cases"]:20

    classDef discover fill:#3270DB,stroke:#3270DB,stroke-width:1px;
    classDef design fill:#0F41B5,stroke:#0F41B5,stroke-width:1px;
    classDef deliver fill:#0E2045,stroke:#0E2045,stroke-width:1px;
    classDef buffer fill:#D5EFDC,stroke:#1F883D,stroke-width:1px;
    classDef cross fill:#FFFFFF,stroke:#0F41B5,stroke-width:1px;

    class P1 discover
    class P2 design
    class P3 deliver
    class B1,B2 buffer
    class X cross
```

The buffers between the waves are part of phase 3. [Cross-project use cases](./cross-project-use-cases/) are a workstream that runs alongside all phases.

The total duration and the proportions of the phases are guidelines. They are adapted to your specific situation during phase 1.

### Plan buffers

Plan explicit buffers after each gate and between the waves. Approvals by the steering committee, coordination with data protection and IT security, and rework after test migrations take time that is easily overlooked in planning.

Reserve these buffers for the unexpected. Do not use them for additional scope or to move further projects forward.

## Across all phases

Two topics are not limited to a single phase:

- **[Project classification and wave planning](./classification-and-wave-planning/)** determines whether, how and when each project is migrated. It starts with an initial assessment in Discover, is finalized in Design and is refined after each wave in Deliver.
- **[Cross-project use cases](./cross-project-use-cases/)** are a separate workstream that runs alongside all three phases. It ensures that reporting, portfolio management and links between projects work throughout the migration.

## Guiding principles

- **Understand first, then decide.** Each phase ends with a gate at which you make a deliberate decision on how to proceed.
- **Validate before scaling.** Phase 3 executes a plan that was tested under real conditions in phase 2.
- **Ways of working, not just data.** The focus is on feature parity and on whether OpenProject works for the workflows of your teams.
- **Portfolio view.** Projects, dependencies and cross-project use cases are planned together.
- **Bring people along.** Key users, change management and communication are part of every phase.

## Get support

You can use the framework on your own or with external support. The [OpenProject consulting team](https://www.openproject.org/training-and-consulting/#consulting) and our [partners](https://www.openproject.org/partners/) can support you in individual phases or throughout the entire migration.

## Related documentation

- [Organizational checklists](./checklists/): decisions, acceptance, go-live, rollback and archiving
- [Pre-migration checklist](../jira-migrator/pre-migration-checklist/) and [post-migration checklist](../jira-migrator/post-migration-checklist/): technical steps in Jira and OpenProject
- [Jira Migrator](../jira-migrator/): import tool for Jira data, including supported data and current limitations
- [Combined Confluence and Jira migration](../combined-confluence-and-jira-migration/): how links between Jira and Confluence keep working
- [Jira migration FAQ](../faq/): answers to frequently asked questions
