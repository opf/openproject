---
sidebar_navigation:
  title: "Phase 1: Discover"
  priority: 990
description: Phase 1 of the Jira migration framework - assess your Jira environment, define the migration scope and prepare the go/no-go decision.
keywords: Jira migration framework, Discover phase, Jira assessment, migration scope, go/no-go decision
---

# Phase 1: Discover

Analyze and decide

**Phase completion:** Go/no-go decision by the project sponsor or steering committee

## Goal

Understand the starting point, define the scope of the migration, and clarify the timeline, budget and organizational conditions. The phase results in a sound basis for deciding on the migration project.

## Activities

- Define the project team and roles (internal, OpenProject, partner), each with their capacity
- Carry out a technical assessment of the Jira environment: instances and environments, users, projects, issues, issue types, custom fields, workflows, apps and plugins, scripts, and interfaces (for example directory services, APIs, webhooks and reporting tools)
- Carry out an organizational assessment: administration model (centralized or decentralized), degree of standardization, existing documentation, and knowledge holders (internal or external)
- Take stock of data quality in Jira, and define rules for the data clean-up: what is deleted, merged or converted (for example duplicates, outdated entries, inconsistent field values and unused custom fields)
- Review the contractual conditions: license terms, renewal options and costs
- Determine the required OpenProject edition, number of users and Enterprise add-ons, and include the costs in the budget
- Clarify whether Confluence is also to be replaced, and plan this as a separate project (see [Combined Confluence and Jira migration](../../combined-confluence-and-jira-migration/))
- Conduct stakeholder interviews and workshops to capture the status quo, including the consumers of cross-project reports (for example management and PMO)
- Record [cross-project use cases](../cross-project-use-cases/): reporting, dashboards, portfolio management, links, time tracking and shared configurations
- [Classify the projects](../classification-and-wave-planning/) together with the business units: level 1 completely, level 2 as an initial assessment
- Record gaps in feature parity, and classify them as recurring (many projects) or individual (single projects)
- [Decide how to handle data that is not migrated](../checklists/#data-that-is-not-migrated) and [restricted content](../checklists/#restricted-content)
- Position the projects roughly in the [wave planning matrix](../classification-and-wave-planning/#wave-planning-when-is-it-migrated)
- Develop the target vision, risks and a high-level roadmap in workshops
- Draft a high-level target architecture, including hosting and user management
- Involve data protection, IT security and, where applicable, the works council at an early stage
- Provide OpenProject admin training for the core admin team
- Identify [pilot candidates](../design/#pilots) and key users

> [!TIP]
> **Works council:** In Germany, the works council generally has a right of co-determination when new IT systems are introduced. If it is involved too late, the project can be delayed by months. This is why its involvement belongs in phase 1.

## Results

- The inventory of the Jira environment (technical and organizational) is available
- All projects are classified on level 1, and an initial level 2 assessment is available for the projects to be migrated
- Use cases that cannot be covered (apps, configurations) are identified and classified as recurring or individual
- Decisions on data that is not migrated and on content with restricted access are documented
- Cross-project use cases and dependencies between projects are documented
- Dependencies on the IT infrastructure (directory service, interfaces) are documented
- Data quality is assessed, and the rules for the data clean-up are agreed
- The high-level target architecture is available, including the hosting decision and user management
- Candidates for the showcase, reference and cluster pilots as well as key users are identified
- The project team is in place, and high-level resource, budget and time plans are available, including [buffers](../#plan-buffers)
- The required OpenProject edition, number of users and add-ons are determined
- The read-only or shutdown date for Jira is set, based on the remaining license term
- The admin team has completed the OpenProject admin training

## Next step

Complete the [planning checklist](../checklists/#planning). After a positive go/no-go decision, continue with [Phase 2: Design](../design/).
