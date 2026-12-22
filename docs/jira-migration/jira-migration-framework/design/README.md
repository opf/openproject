---
sidebar_navigation:
  title: "Phase 2: Design"
  priority: 980
description: Phase 2 of the Jira migration framework - create an implementation plan, validate it in three pilots and prepare organization and infrastructure.
keywords: Jira migration framework, Design phase, implementation plan, test migration, pilot, change management
---

# Phase 2: Design

Plan and validate

**Phase completion:** Approval of the implementation plan

## Goal

Create a complete implementation plan that has been validated in pilots, and prepare the organization and infrastructure so that phase 3 can be carried out as planned. The pilots are a means to an end: the decisive result is a reliable plan.

## Activities

- Finalize and set up the target infrastructure (production and test environments, user management and SSO, backup)
- Define the mapping from Jira to OpenProject (issue types, statuses and workflows, custom fields, roles and permissions), and agree on common names for types, statuses and priorities across projects
- Clean up shared configuration and the data of the pilot projects in Jira before the test migrations, according to the rules from phase 1
- Carry out [test migrations](#test-migrations), including special cases in the data, and define the migration procedure
- Define standard checks, acceptance criteria and [go-live criteria](../checklists/#go-live-criteria), including which defects block a cutover
- Carry out a [technical dry run](#technical-dry-run) with a test project before the first pilot
- Finalize the [level 2 classification](../project-classification/#level-2-how-is-it-migrated) for each project together with the business unit
- Run and evaluate [three pilots](../pilot-strategy/) (showcase, reference and edge case) against predefined success criteria
- Design and validate the target vision for [cross-project use cases](../cross-project-use-cases/) (for example portfolio and project overviews, cross-project reports and, where applicable, a BI connection)
- Define an interim solution for the period in which both systems run in parallel (for example combined reporting from Jira and OpenProject)
- Create the [wave plan](../wave-planning/) and resource plan based on the matrix and the dependency clusters, including [buffers](../#plan-buffers)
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
> These special cases concern the *data*. The [edge-case pilot](../pilot-strategy/#edge-case-pilot) has a different purpose. It tests whether *workflows* are viable with low feature parity.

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
