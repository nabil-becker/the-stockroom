---
name: flow-structured
description: "Takes bound work from plan to an accepted prototype: plan, build, blocked, review. Use once a request is bound to work."
metadata:
  version: "0.1.0"
  tier: state-machine
  uses: "flow-plan flow-build flow-seal-check"
  runs: job
---

# Structured

## Flow

```mermaid
stateDiagram-v2
    [*] --> Plan
    Plan --> Build: operator says go, or low impact
    Build --> Review: working prototype
    Build --> Plan: target is wrong
    Review --> Build: an example is not met
    Review --> Plan: something new
    Plan --> Blocked: cannot move
    Build --> Blocked: cannot move
    Blocked --> Plan: back where it left
    Blocked --> Build: back where it left
    Review --> [*]: accepted
    Plan --> [*]: parked
    Build --> [*]: parked
    Blocked --> [*]: parked
```

| State | Done when | Next | On failure | Gate |
|---|---|---|---|---|
| Plan | The issue holds the examples, today's results and the steps | `Build` | `Blocked`, max 3 | yes |
| Build | Every test passes on the running prototype | `Review` | `Plan` if the target is wrong, else `Blocked`, max 3 | no |
| Blocked | What it waits for has arrived | `Plan` or `Build` | Check again, max 3, then remind the operator and wait | no |
| Review | The answer is on the issue: accepted, not met, or something new | `Build`, `Plan` or `[*]` | Stay and wait | yes |

`Plan` is run by `flow-plan`, `Build` by `flow-build`. `Blocked` and `Review` are each one wait.

- The Plan gate is the go, once per target. Low-impact work has no separate go.
- Before building on something, run `flow-seal-check`.
- A missed example or a bug goes from Review straight back to Build, with no new go.
- **Skip what is already true:** on entering Plan or Build, start at the first step whose "done when" does not
  hold.

## Measure

Time spent in Blocked; passes through Review per target.
