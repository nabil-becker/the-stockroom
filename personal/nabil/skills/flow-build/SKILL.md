---
name: flow-build
description: "Builds a planned target test first: write the failing checks, make them pass, prove the whole prototype runs. Use after the go."
metadata:
  version: "0.1.0"
  tier: state-machine
  uses: "pr-lifecycle flow-regression-test"
---

# Build

## Flow

```mermaid
stateDiagram-v2
    [*] --> Test
    Test --> Make
    Make --> Prove
    Prove --> Make: a test fails
    Prove --> [*]
```

| State | Done when | Next | On failure | Gate |
|---|---|---|---|---|
| Test | Each failing example, and each bug, is a check that runs and fails for the expected reason | `Make` | Retry, max 2, then go back to planning: the example cannot be checked | no |
| Make | Each step has a PR with green checks | `Prove` | Retry, max 3 per step, then leave as blocked | no |
| Prove | From a clean start, the prototype runs and every test passes together, old ones included | `[*]` | `Make`, max 3, then leave as blocked | no |

`Make` follows `pr-lifecycle` for each step. Keep every test: see `flow-regression-test`. Give jobs of more than
a few commands to subagents and keep the decisions in the main session.

## Measure

Retries per step; tests that fail in Prove.
