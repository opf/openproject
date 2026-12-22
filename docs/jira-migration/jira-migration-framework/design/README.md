---
sidebar_navigation:
  title: "Phase 2: Design"
  priority: 980
description: Phase 2 of the Jira migration framework - create an implementation plan, validate it in three pilots and prepare organization and infrastructure.
keywords: Jira migration framework, Design phase, implementation plan, test migration, showcase pilot, reference pilot, edge-case pilot, change management
---

# Phase 2: Design

Plan and validate

**Phase completion:** Approval of the implementation plan

| Topic                               | Content                                                                  |
| ----------------------------------- | ------------------------------------------------------------------------ |
| [Goal](#goal)                       | What phase 2 achieves                                                    |
| [Activities](#activities)           | What to do in phase 2                                                    |
| [Test migrations](#test-migrations) | Technical dry run and special cases in the data                          |
| [Pilots](#pilots)                   | Showcase, reference and edge-case pilot, including criteria and sequence |
| [Results](#results)                 | What is available at the end of phase 2                                  |

## Goal

Create a complete implementation plan that has been validated in pilots, and prepare the organization and infrastructure so that phase 3 can be carried out as planned. The pilots are a means to an end: the decisive result is a reliable plan.

## Activities

- Finalize and set up the target infrastructure (production and test environments, user management and SSO, backup)
- Define the mapping from Jira to OpenProject (issue types, statuses and workflows, custom fields, roles and permissions), and agree on common names for types, statuses and priorities across projects
- Clean up shared configuration and the data of the pilot projects in Jira before the test migrations, according to the rules from phase 1
- Carry out [test migrations](#test-migrations), including special cases in the data, and define the migration procedure
- Define standard checks, acceptance criteria and [go-live criteria](../checklists/#go-live-criteria), including which defects block a cutover
- Carry out a [technical dry run](#technical-dry-run) with a test project before the first pilot
- Finalize the [level 2 classification](../classification-and-wave-planning/#level-2-how-is-it-migrated) for each project together with the business unit
- Run and evaluate [three pilots](#pilots) (showcase, reference and edge case) against predefined success criteria
- Design and validate the target vision for [cross-project use cases](../cross-project-use-cases/) (for example portfolio and project overviews, cross-project reports and, where applicable, a BI connection)
- Define an interim solution for the period in which both systems run in parallel (for example combined reporting from Jira and OpenProject)
- Create the [wave plan](../classification-and-wave-planning/#wave-planning-when-is-it-migrated) and resource plan based on the matrix and the dependency clusters, including [buffers](../#plan-buffers)
- Develop a change concept (training, onboarding, communication)
- Develop a support, governance and operations concept
- Develop an [archiving concept](../checklists/#before-jira-is-shut-down) for legacy data, including access after Jira is shut down
- Prepare decision papers for use cases that cannot be covered

> [!TIP]
> **Data clean-up:** Do not clean up all projects at once in phase 2. Teams continue to work in Jira, so data that is cleaned up early becomes outdated again before a late wave. Clean up the data of the remaining projects during the preparation of their wave. Projects with the paths Rebuild and Restart usually need little or no clean-up.

## Test migrations

Complete the checklist [before the first test migration](../checklists/#before-the-first-test-migration). Check the [current status and limitations](../../jira-migrator/) of the Jira Migrator when you define your migration procedure. The [field mapping reference](../../jira-migrator/field-mapping/) describes how Jira data is mapped.

### Technical dry run

Before the first pilot, migrate a representative standard or test project completely in the test environment. The dry run is purely technical and does not involve key users. It ensures that technical problems do not first appear in the showcase pilot, which is meant to create enthusiasm.

1. Migrate the project completely, using the defined mapping.
2. Run the [standard checks](../checklists/#standard-checks-after-each-migration) and record how long the migration takes.
3. Fix the problems found, and adjust the mapping and migration procedure.
4. Remove the migrated project and repeat the dry run until no showstoppers remain.

### Special cases in the data

The risks of a data migration often lie in the exceptions. Search for them specifically in Jira and include them in the test migrations, before they appear in a production wave. The pre-migration checklist contains a list of [typical special cases](../../jira-migrator/pre-migration-checklist/#special-cases-to-test).

> [!NOTE]
> These special cases concern the *data*. The [edge-case pilot](#edge-case-pilot) has a different purpose. It tests whether *workflows* are viable with low feature parity.

## Pilots

Three pilots with different purposes validate the implementation plan. Each one answers a different question: Are users enthusiastic about OpenProject? Does the implementation plan hold up in practice? Do the workflows of the teams still work where feature parity is low?

| Pilot | Purpose | Selection criteria | Matrix position | Validates |
| ----- | ------- | ------------------ | --------------- | --------- |
| **Showcase pilot** | Create enthusiasm and enable key users to act as multipliers | Project owned by key users, high feature parity, visible in the organization | Quick wins | Basic migration procedure, infrastructure, onboarding, training concept |
| **Reference pilot** | Validate the implementation plan under real conditions | Typical for most of the portfolio, most common level 2 path, typical gaps | Upper middle | Mapping, effort estimate, acceptance criteria, cutover, handling of gaps |
| **Edge-case pilot** | Test whether workflows are viable with low feature parity | Low feature parity, low complexity, team open to co-design | Rethink | Acceptance of workarounds, blocking gaps, boundary between adapting and replacing |

The matrix positions refer to the [wave planning matrix](../classification-and-wave-planning/#wave-planning-when-is-it-migrated). The level 2 paths are described in the [project classification](../classification-and-wave-planning/#level-2-how-is-it-migrated).

### Showcase pilot

The showcase pilot is in the hands of key users. A success story told by respected colleagues is more convincing than any presentation. The key users also get to know OpenProject from its best side and become convinced multipliers.

### Reference pilot

The reference pilot needs to test the difficult parts of the plan. It therefore includes at least one typical gap, the most common level 2 migration path (usually Remodel) and at least one real [cross-project use case](../cross-project-use-cases/).

### Edge-case pilot

The greatest risk of a migration often lies not in the technology, but in teams being unable to map their workflows. This can only be tested in everyday work. The edge-case pilot is deliberately taken from the **Rethink** quadrant: the low complexity ensures that technical problems do not distort the result.

To prevent frustration, the following rules apply:

- The pilot is openly communicated as an experiment and co-design, not as a migration
- Success means a well-founded decision, not necessarily acceptance. "This workflow belongs in a different tool" is also a good result
- Acceptance criteria for workarounds are agreed in advance, and process owners and experienced team members take part in the evaluation
- Jira remains available as a fallback during the pilot
- The findings are fed back to OpenProject product management in a structured way. This gives the pilot team real influence on the roadmap

### Criteria for all pilots

- Real daily work in OpenProject, not a demo setup
- At least one key user as a champion for each pilot, so that the network of multipliers grows with every pilot
- A team with capacity and a named contact person, and no critical deadlines during the pilot period
- A limited time frame, for example 6–8 weeks of productive use for each pilot
- Validation with the [standard checks](../checklists/#standard-checks-after-each-migration)
- Success criteria agreed in advance, for example validated data, ability to work productively, satisfaction, and effort compared to the estimate
- A clear fallback in case something goes wrong (Jira remains available in read-only mode)

### Sequence of the pilots

1. A **[technical dry run](#technical-dry-run)** with a test project takes place before the first pilot. It uncovers technical problems before key users are involved.
2. The **showcase pilot** is the first pilot. Its risk is low, it confirms the infrastructure and migration procedure with real users, and its success creates momentum. It also enables the key users early on, so that they can support the other two pilots as champions.
3. The **reference pilot** and the **edge-case pilot** follow, either in parallel or slightly staggered.

## Results

- **The validated implementation plan for phase 3 is available and approved** (waves, resources, migration procedure including mapping, acceptance and go-live criteria, cutover procedure)
- All three pilots are completed and evaluated, and the findings are incorporated into the implementation plan
- The technical dry run was completed without open showstoppers before the first pilot
- The production and test environments are ready for operation, including user management
- The target vision and interim solution for cross-project use cases are validated
- The change concept is available (training and onboarding plan, communication plan)
- The support, governance and operations concept is available (Who does what? Who is allowed to do what? Which internal services are available?)
- The archiving concept for legacy data is available
- A decision and a roadmap are available for use cases that cannot be covered, where applicable with replacement tools as separate projects
- The migration team is enabled, and key users are enabled to act as multipliers

## Next step

Once the implementation plan is approved, continue with [Phase 3: Deliver](../deliver/).
