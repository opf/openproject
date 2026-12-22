---
sidebar_navigation:
  title: "Phase 1: Discover"
  priority: 990
description: Phase 1 of the Jira migration framework - assess your Jira environment, define the migration scope and prepare the go/no-go decision.
keywords: Jira migration framework, Discover phase, Jira assessment, migration scope, go/no-go decision
---

# Phase 1: Discover

**Analyze and decide:** What do we have, what do we need, and is the move worthwhile?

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
    classDef gate fill:#1F883D,stroke:#1F883D,stroke-width:1px,color:#FFFFFF;
    classDef faded fill:#E7EEFC,stroke:#AFC6F4,stroke-width:1px,color:#3270DB;

    class P1 discover
    class G1 gate
    class P2,G2,P3,G3 faded
```

| Main result | Phase completion |
| ----------- | ---------------- |
| A sound basis for decision-making, including project classification, high-level target architecture and outline plan | Go/no-go decision by the project sponsor or steering committee |

## Goal

Understand the starting point, define the scope of the migration, and clarify the timeline, budget and organizational conditions. The phase results in a sound basis for deciding on the migration project.

## Activities

### Project setup

- Define the project team and roles (internal and external), each with their capacity
- Involve data protection and IT security at an early stage
- Provide OpenProject admin training for the core admin team

### Assessment

- Carry out a technical assessment of the Jira environment: instances and environments, users, projects, issues, issue types, custom fields, workflows, apps and plugins, scripts, and interfaces (for example directory services, APIs, webhooks and reporting tools)
- Carry out an organizational assessment: administration model (centralized or decentralized), degree of standardization, existing documentation, and knowledge holders (internal or external)
- Take stock of data quality in Jira, and define rules for the data clean-up: what is deleted, merged or converted (for example duplicates, outdated entries, inconsistent field values and unused custom fields)
- Review the contractual conditions: license terms, renewal options and costs
- Conduct stakeholder interviews and workshops to capture the status quo, including the consumers of cross-project reports (for example management and PMO)
- Record [cross-project use cases](../cross-project-use-cases/): reporting, dashboards, portfolio management, links, time tracking and shared configurations
- Record gaps in feature parity, and classify them as recurring (many projects) or individual (single projects)

### Decisions and planning

- Develop the target vision, risks and a high-level roadmap in workshops
- [Classify the projects](../classification-and-wave-planning/) together with the business units: level 1 completely, level 2 as an initial assessment
- Position the projects roughly in the [wave planning matrix](../classification-and-wave-planning/#wave-planning-when-is-it-migrated)
- [Decide how to handle data that is not migrated](../checklists/#data-that-is-not-migrated) and [restricted content](../checklists/#restricted-content)
- Clarify whether Confluence is also to be replaced, and plan this as a separate project (see [Combined Confluence and Jira migration](../../combined-confluence-and-jira-migration/))
- Identify content that is only kept in Confluence because Jira lacked the features for it, for example project reports, and decide whether to move it to OpenProject. The Jira Migrator does not import this content, so plan the move as a separate task
- Draft a high-level target architecture, including hosting and user management
- Determine the required OpenProject edition, number of users and Enterprise add-ons, and include the costs in the budget

### Preparation for phase 2

- Select the projects for the [three pilots](../design/#pilots) and the key users, and confirm their participation with the business units
- Prepare the [fit-gap workshops](../design/#fit-gap-workshops): determine which projects need one, collect their gaps and critical workflows, name the participants from the business units, and include the workshops in the schedule

## Results

**Project setup**

- The project team is in place
- The admin team has completed the OpenProject admin training

**Assessment**

- The inventory of the Jira environment (technical and organizational) is available
- Data quality is assessed, and the rules for the data clean-up are agreed
- Cross-project use cases and dependencies between projects are documented
- Dependencies on the IT infrastructure (directory service, interfaces) are documented
- Use cases that cannot be covered (apps, configurations) are identified and classified as recurring or individual

**Decisions and planning**

- All projects are classified on level 1, and an initial level 2 assessment is available for the projects to be migrated
- Decisions on data that is not migrated and on content with restricted access are documented
- The high-level target architecture is available, including the hosting decision and user management
- The required OpenProject edition, number of users and add-ons are determined
- High-level resource, budget and time plans are available, including [buffers](../#plan-buffers)
- The read-only or shutdown date for Jira is set, based on the remaining license term

**Preparation for phase 2**

- The projects for the showcase, reference and cluster pilots as well as the key users are selected
- The projects that need a fit-gap workshop are identified, and the workshops are prepared and scheduled

## Next step

After a positive go/no-go decision, continue with [Phase 2: Design](../design/).
