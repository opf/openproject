---
sidebar_navigation:
  title: "Phase 3: Deliver"
  priority: 970
description: Phase 3 of the Jira migration framework - migrate in waves, enable all users, establish regular operation and shut down Jira.
keywords: Jira migration framework, Deliver phase, migration waves, cutover, hypercare, Jira shutdown
---

# Phase 3: Deliver

**Migrate and hand over:** How do we bring all teams safely into regular operation?

```mermaid
%%{init: {'theme':'base', 'themeVariables': {'lineColor':'#3270DB', 'textColor':'#0E2045'}}}%%
flowchart LR
    P1["<b>1. Discover</b>"]
    G1{{"Go/no-go decision"}}
    P2["<b>2. Design</b>"]
    G2{{"Plan approval"}}
    P3["<b>3. Deliver</b>"]
    G3{{"Project acceptance"}}

    P1 --> G1 --> P2 --> G2 --> P3 --> G3

    classDef current fill:#0F41B5,stroke:#0F41B5,stroke-width:1px,color:#FFFFFF;
    classDef gate fill:#1F883D,stroke:#1F883D,stroke-width:1px,color:#FFFFFF;
    classDef other fill:#E7EEFC,stroke:#AFC6F4,stroke-width:1px,color:#3270DB;

    class P3 current
    class G3 gate
    class P1,G1,P2,G2 other
```

| Main result | Phase completion |
| ----------- | ---------------- |
| A migrated and enabled organization, with Jira shut down | Formal project acceptance |

## Goal

Carry out the migration in waves, enable all users, establish regular operation and replace Jira.

## Steps in each wave

Every wave follows the same cycle. The findings from one wave improve the next.

```mermaid
%%{init: {'theme':'base', 'themeVariables': {'lineColor':'#3270DB', 'textColor':'#0E2045', 'edgeLabelBackground':'#E7EEFC'}}}%%
flowchart LR
    A["<b>Preparation</b><br/>Communication, training,<br/>data clean-up"]
    B["<b>Migration</b><br/>Data and<br/>configuration"]
    C["<b>Validation</b><br/>Acceptance by<br/>business unit"]
    D["<b>Cutover</b><br/>Jira projects<br/>read-only"]
    E["<b>Hypercare</b><br/>Intensive<br/>support"]

    A --> B --> C --> D --> E
    E -. "Lessons learned feed into the next wave" .-> A

    classDef primary fill:#0F41B5,stroke:#0F41B5,stroke-width:1px,color:#FFFFFF;

    class A,B,C,D,E primary
```

The [standard checks](../checklists/#standard-checks-after-each-migration) are carried out during validation. The [go-live criteria](../checklists/#go-live-criteria) determine whether the cutover can take place. Defects that do not block the cutover are added to a follow-up list and fixed during hypercare.

## Activities

### In each wave

- Carry out the waves according to the implementation plan: preparation, migration, validation and acceptance by the business unit, cutover, and hypercare
- Clean up the data of the projects in Jira before each wave, according to the rules from phase 1
- Check before each wave whether the decisions from the [fit-gap workshops](../design/#fit-gap-workshops) are still valid
- Complete the checklist [before each cutover](../checklists/#before-each-cutover), including user information, backup and [rollback plan](../checklists/#backup-and-rollback-plan)
- Run [interim reporting](../cross-project-use-cases/) for each wave, and switch it off as soon as all affected projects are migrated
- Collect lessons learned after each wave, and update the procedure, effort estimates and [matrix](../classification-and-wave-planning/#wave-planning-when-is-it-migrated)
- Keep the planned [buffers](../#plan-buffers) between the waves free for rework and unexpected events

### Regular operation and Jira shutdown

- Introduce support and governance processes
- Hand over operational processes to the operations team (backup, updates, monitoring)
- Continuously improve configuration and ways of working
- Shut down Jira: archive the remaining data, test [access to the archive](../checklists/#before-jira-is-shut-down) and cancel the licenses

## Results

**Migration and acceptance**

- All data, projects, users and use cases in scope are migrated and accepted
- The follow-up lists from all waves are completed
- Cross-project use cases are fully covered in OpenProject
- All users are enabled according to their role

**Regular operation and Jira shutdown**

- Support and governance processes are established
- Operational processes are established, and the operations team works confidently and independently
- Jira is shut down, and the remaining data is archived and accessible when needed
- The project closure is documented, including lessons learned
