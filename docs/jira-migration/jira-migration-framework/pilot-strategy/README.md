---
sidebar_navigation:
  title: Pilot strategy
  priority: 940
description: Validate your Jira migration plan with three pilots - showcase, reference and edge case - before migrating in waves.
keywords: Jira migration framework, pilot strategy, showcase pilot, reference pilot, edge-case pilot, key users
---

# Pilot strategy

Three pilots with different purposes are carried out in [phase 2](../design/). Each one answers a different question: Are users enthusiastic about OpenProject? Does the implementation plan hold up in practice? Do the workflows of the teams still work where feature parity is low?

| Pilot | Purpose | Selection criteria | Matrix position | Validates |
| ----- | ------- | ------------------ | --------------- | --------- |
| **Showcase pilot** | Create enthusiasm and enable key users to act as multipliers | Project owned by key users, high feature parity, visible in the organization | Quick wins | Basic migration procedure, infrastructure, onboarding, training concept |
| **Reference pilot** | Validate the implementation plan under real conditions | Typical for most of the portfolio, most common level 2 path, typical gaps | Upper middle | Mapping, effort estimate, acceptance criteria, cutover, handling of gaps |
| **Edge-case pilot** | Test whether workflows are viable with low feature parity | Low feature parity, low complexity, team open to co-design | Rethink | Acceptance of workarounds, blocking gaps, boundary between adapting and replacing |

The matrix positions refer to the [wave planning matrix](../wave-planning/). The level 2 paths are described in the [project classification](../project-classification/).

## Specific requirements for each pilot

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

## Criteria for all pilots

- Real daily work in OpenProject, not a demo setup
- At least one key user as a champion for each pilot, so that the network of multipliers grows with every pilot
- A team with capacity and a named contact person, and no critical deadlines during the pilot period
- A limited time frame, for example 6–8 weeks of productive use for each pilot
- Validation with the [standard checks](../checklists/#standard-checks-after-each-migration)
- Success criteria agreed in advance, for example validated data, ability to work productively, satisfaction, and effort compared to the estimate
- A clear fallback in case something goes wrong (Jira remains available in read-only mode)

## Sequence

1. A **[technical dry run](../design/#technical-dry-run)** with a test project takes place before the first pilot. It uncovers technical problems before key users are involved.
2. The **showcase pilot** is the first pilot. Its risk is low, it confirms the infrastructure and migration procedure with real users, and its success creates momentum. It also enables the key users early on, so that they can support the other two pilots as champions.
3. The **reference pilot** and the **edge-case pilot** follow, either in parallel or slightly staggered.
