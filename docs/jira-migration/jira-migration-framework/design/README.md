---
sidebar_navigation:
  title: "Phase 2: Design"
  priority: 980
description: Phase 2 of the Jira migration framework - create an implementation plan, validate it in three pilots and prepare organization and infrastructure.
keywords: Jira migration framework, Design phase, implementation plan, test migration, showcase pilot, reference pilot, cluster pilot, fit-gap workshop, change management
---

# Phase 2: Design

**Plan and validate:** How exactly do we implement the migration, and does it work in practice?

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

    classDef design fill:#0F41B5,stroke:#0F41B5,stroke-width:1px,color:#FFFFFF;
    classDef gate fill:#1F883D,stroke:#1F883D,stroke-width:1px,color:#FFFFFF;
    classDef faded fill:#E7EEFC,stroke:#AFC6F4,stroke-width:1px,color:#3270DB;

    class P2 design
    class G2 gate
    class P1,G1,P3,G3 faded
```

| Main result | Phase completion |
| ----------- | ---------------- |
| An implementation plan for phase 3, validated in [three pilots](#pilots), and infrastructure that is ready for operation | Approval of the implementation plan |

| Topic                                   | Content                                                                |
| --------------------------------------- | ---------------------------------------------------------------------- |
| [Goal](#goal)                           | What phase 2 achieves                                                  |
| [Activities](#activities)               | What to do in phase 2                                                  |
| [Test migrations](#test-migrations)     | How to find and fix technical problems before the first pilot          |
| [Pilots](#pilots)                       | Showcase, reference and cluster pilot, including criteria and sequence |
| [Fit-gap workshops](#fit-gap-workshops) | How to handle gaps that only affect individual projects                |
| [Results](#results)                     | What is available at the end of phase 2                                |

## Goal

Create a complete implementation plan that has been validated in pilots, and prepare the organization and infrastructure so that phase 3 can be carried out as planned.

The [three pilots](#pilots) are the central part of this phase. In the pilots, teams do their real daily work in OpenProject for the first time. This shows whether the plan holds up in practice, and the findings turn a draft into a reliable implementation plan.

```mermaid
%%{init: {'theme':'base', 'flowchart': {'padding':6, 'nodeSpacing':30, 'rankSpacing':30}, 'themeVariables': {'lineColor':'#3270DB', 'textColor':'#0E2045', 'edgeLabelBackground':'#E7EEFC'}}}%%
flowchart LR
    T["<div style='width:188px;height:72px;padding-top:0px'><b>Preparation</b><br/>Mapping and<br/>test migrations</div>"]
    S["<div style='width:188px;height:60px;padding-top:12px'><b>Showcase pilot</b><br/>Create enthusiasm</div>"]
    R["<div style='width:188px;height:72px;padding-top:0px'><b>Reference pilot</b><br/>Validate the plan for<br/>typical projects</div>"]
    C["<div style='width:188px;height:72px;padding-top:0px'><b>Cluster pilot</b><br/>Validate cross-project<br/>use cases</div>"]
    P{{"<div style='width:164px;height:63px;padding-top:15px'>Plan<br/>approval</div>"}}

    T --> S
    S --> R & C
    R & C --> P

    classDef preparation fill:#E7EEFC,stroke:#0F41B5,stroke-width:1px,color:#0F41B5;
    classDef design fill:#0F41B5,stroke:#0F41B5,stroke-width:1px,color:#FFFFFF;
    classDef gate fill:#1F883D,stroke:#1F883D,stroke-width:1px,color:#FFFFFF;

    class T preparation
    class S,R,C design
    class P gate
```

## Activities

### Infrastructure and target model

- Finalize and set up the target infrastructure (production and test environments, user management and SSO, backup)
- Define the mapping from Jira to OpenProject (issue types, statuses and workflows, custom fields, roles and permissions), and agree on common names for types, statuses and priorities across projects
- Design the target vision for [cross-project use cases](../cross-project-use-cases/) (for example portfolio and project overviews, cross-project reports and, where applicable, a BI connection)
- Define an interim solution for the period in which both systems run in parallel (for example combined reporting from Jira and OpenProject)

### Pilot preparation

- Clean up shared configuration and the data of the pilot projects in Jira before the test migrations, according to the rules from phase 1
- Define standard checks, acceptance criteria and [go-live criteria](../checklists/#go-live-criteria), including which defects block a cutover
- Carry out [test migrations](#test-migrations), including special cases in the data, before the first pilot, and define the migration procedure
- Agree on success criteria for each pilot with the teams selected in phase 1

> [!TIP]
> **Data clean-up:** Do not clean up all projects at once in phase 2. Teams continue to work in Jira, so data that is cleaned up early becomes outdated again before a late wave. Clean up the data of the remaining projects during the preparation of their wave. Projects with the paths Rebuild and Restart usually need little or no clean-up.

### Pilot execution

- Run the [showcase pilot](#showcase-pilot) with the key users
- Run the [reference pilot](#reference-pilot) and the [cluster pilot](#cluster-pilot), supported by the key users as champions
- Evaluate the pilots against the success criteria
- Incorporate the findings into the mapping, the migration procedure and the implementation plan

### Decisions and wave planning

- Carry out [fit-gap workshops](#fit-gap-workshops) for projects with individual gaps, and define and test how gaps are handled (acceptance criteria, decision paths, feedback to product management)
- Prepare decision papers for use cases that cannot be covered
- Finalize the [level 2 classification](../classification-and-wave-planning/#level-2-how-is-it-migrated) for each project together with the business unit
- Create the [wave plan](../classification-and-wave-planning/#wave-planning-when-is-it-migrated) and resource plan based on the matrix and the dependency clusters, including [buffers](../#plan-buffers)

### Change, support and archiving

- Develop a change concept (training, onboarding, communication)
- Develop a support, governance and operations concept
- Develop an [archiving concept](../checklists/#before-jira-is-shut-down) for legacy data, including access after Jira is shut down

## Test migrations

Before the first pilot, carry out test migrations in the test environment. They are purely technical and do not involve key users. They ensure that technical problems do not first appear in the showcase pilot, which is meant to create enthusiasm.

Complete the checklist [before the first test migration](../checklists/#before-the-first-test-migration), and check the [current status and limitations](../../jira-migrator/) of the Jira Migrator. The [field mapping reference](../../jira-migrator/field-mapping/) describes how Jira data is mapped.

1. Migrate a representative standard or test project completely, using the defined mapping.
2. Include special cases in the data. The risks of a data migration often lie in the exceptions, so search for them specifically in Jira. The pre-migration checklist contains a list of [typical special cases](../../jira-migrator/pre-migration-checklist/#special-cases-to-test).
3. Run the [standard checks](../checklists/#standard-checks-after-each-migration) and record how long the migration takes.
4. Fix the problems found, adjust the mapping and migration procedure, and document the settings required in Jira and OpenProject.
5. Remove the migrated data and repeat the test migration until no showstoppers remain.
6. Repeat the measurement with one of your largest projects, because the import time of a small project cannot simply be extrapolated.

## Pilots

Three pilots with different purposes validate the implementation plan. Each one answers a different question: Are users enthusiastic about OpenProject? Does the implementation plan hold up in practice for typical projects? Does the migration also work across project boundaries?

| Pilot | Purpose | Selection criteria | Matrix position | Validates |
| ----- | ------- | ------------------ | --------------- | --------- |
| **Showcase pilot** | Create enthusiasm and enable key users to act as multipliers | Project owned by key users, high feature parity, visible in the organization | Quick wins | Basic migration procedure, infrastructure, onboarding, training concept |
| **Reference pilot** | Validate the implementation plan for typical projects | Typical for most of the portfolio, most common level 2 path, most common recurring gaps | Upper middle | Mapping, effort estimate, acceptance criteria, cutover, handling of recurring gaps |
| **Cluster pilot** | Validate cross-project use cases, dependencies and the transition period | Two to three linked projects with a shared report or overview that is actually used, moderate complexity | Several quadrants possible | Migration of links, cross-project reporting, interim reporting, cluster logic of the wave planning |

The matrix positions refer to the [wave planning matrix](../classification-and-wave-planning/#wave-planning-when-is-it-migrated). The level 2 paths are described in the [project classification](../classification-and-wave-planning/#level-2-how-is-it-migrated).

### Showcase pilot

The showcase pilot is in the hands of key users. A success story told by respected colleagues is more convincing than any presentation. The key users also get to know OpenProject from its best side and become convinced multipliers.

### Reference pilot

The reference pilot needs to test the difficult parts of the plan. It therefore includes the most common level 2 migration path (usually Remodel) and the gaps that occur most often in the portfolio. Only findings on recurring gaps can be applied to many projects.

### Cluster pilot

The showcase pilot and the reference pilot each look at a single project. However, many risks only arise between projects: cross-project reports, links, and the transition period in which data is spread across two systems.

The cluster pilot migrates a small group of linked projects together. If they are deliberately migrated in two steps, the pilot also tests interim reporting. The people who use the report, for example management or the PMO, take part in the evaluation. See [cross-project use cases](../cross-project-use-cases/) for more information.

### Criteria for all pilots

- Real daily work in OpenProject, not a demo setup
- At least one key user as a champion for each pilot, so that the network of multipliers grows with every pilot
- A team with capacity and a named contact person, and no critical deadlines during the pilot period
- A limited time frame, for example 6–8 weeks of productive use for each pilot
- Validation with the [standard checks](../checklists/#standard-checks-after-each-migration)
- Success criteria agreed in advance, for example validated data, ability to work productively, satisfaction, and effort compared to the estimate
- A clear fallback in case something goes wrong (Jira remains available in read-only mode)

### Sequence of the pilots

1. The **[test migrations](#test-migrations)** are completed before the first pilot. They uncover technical problems before key users are involved.
2. The **showcase pilot** is the first pilot. Its risk is low, it confirms the infrastructure and migration procedure with real users, and its success creates momentum. It also enables the key users early on, so that they can support the other two pilots as champions.
3. The **reference pilot** and the **cluster pilot** follow, either in parallel or slightly staggered.

## Fit-gap workshops

Projects with low feature parity usually differ greatly from each other: one depends on a specific app, the next on a complex workflow, and a third on a special report. The findings of a single pilot for such cases could not be applied to other projects. Gaps are therefore handled depending on how often they occur:

- **Recurring gaps** are tested in the [reference pilot](#reference-pilot), because the findings apply to many projects.
- **Individual gaps** are assessed for each project in a fit-gap workshop. The team works through its real workflows with its own data in the test environment. The result is a decision: workaround, adaptation or replacement.

Workshops for projects in the quadrants **Rethink** and **Critical cases** of the [wave planning matrix](../classification-and-wave-planning/#wave-planning-when-is-it-migrated) are prepared in [phase 1](../discover/) and take place in phase 2, before the implementation plan is approved. The decisions affect the wave plan, the budget and the shutdown date for Jira. If a lot of time passes before the wave of a project, briefly check during its preparation whether the decision is still valid, for example because OpenProject now covers the gap.

The first workshops are also used to test how gaps are handled: acceptance criteria, decision paths and feedback to OpenProject product management. After that, this procedure applies to all further workshops.

## Results

**Implementation plan and pilots**

- **The validated implementation plan for phase 3 is available and approved** (waves, resources, migration procedure including mapping, acceptance and go-live criteria, cutover procedure)
- **All three pilots are completed and evaluated**, and the findings are incorporated into the implementation plan
- The test migrations were completed without open showstoppers before the first pilot
- The import times are measured, and the migration windows for the waves can be planned
- The settings required in Jira and OpenProject for the import are tested and documented, for example API access, permissions, server capacity and network access (see [pre-migration checklist](../../jira-migrator/pre-migration-checklist/))

**Infrastructure and target model**

- The production and test environments are ready for operation, including user management
- The target vision and interim solution for cross-project use cases are validated in the cluster pilot

**Decisions on gaps**

- A decision is available for all projects with low feature parity: workaround, adaptation or replacement
- A decision and a roadmap are available for use cases that cannot be covered, where applicable with replacement tools as separate projects

**Change, support and archiving**

- The change concept is available (training and onboarding plan, communication plan)
- The support, governance and operations concept is available (Who does what? Who is allowed to do what? Which internal services are available?)
- The archiving concept for legacy data is available
- The migration team is enabled, and key users are enabled to act as multipliers

## Next step

Once the implementation plan is approved, continue with [Phase 3: Deliver](../deliver/).
