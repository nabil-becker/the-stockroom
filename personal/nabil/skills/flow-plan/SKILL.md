---
name: flow-plan
description: "Plans work backwards from examples: state the target, check what passes today, list the steps. Use when new work needs a plan."
metadata:
  version: "0.1.0"
  tier: state-machine
  uses: "flow-example-to-check flow-seal-check"
  runs: job
---

# Plan

Work backwards (specification by example). The target comes before today's state.

## Flow

```mermaid
stateDiagram-v2
    [*] --> Target
    Target --> Today
    Today --> Steps
    Steps --> Target: target does not hold up
    Steps --> [*]
```

| State | Done when | Next | On failure | Gate |
|---|---|---|---|---|
| Target | The issue has at least one example of done, each with a way to check it, and says what is out | `Today` | Retry, max 3, then leave as blocked | no |
| Today | Each example is marked pass or fail as things stand | `Steps` | Retry, max 2, then leave as blocked | no |
| Steps | Each failing example is covered by a sub-issue, in order | `[*]` | `Target`, max 2, then leave as blocked | yes |

To turn an example into a check, use `flow-example-to-check`. Work starts with an issue: if there is none, open
a placeholder the way the repo's rules say, in that repo, or in `the-boardroom` when there is no repo.

## Measure

Replies it took to reach the go; examples changed after the go.
