---
name: flow-session
description: "The session's top state machine: every session starts unstructured, becomes structured work, and ends done. Use at the start of a session and whenever a message changes what the work is."
metadata:
  version: "0.1.0"
  tier: state-machine
  uses: "flow-unstructured flow-structured flow-close-tally"
  runs: job
---

# Session flow

This is a process flow, not an application and not a security control. Naming the state is what lets things
hook in: entering or leaving a state can start a process. The harness does security; its permission prompts and
the rule to ask before destructive or irreversible actions still apply.

## Flow

```mermaid
stateDiagram-v2
    [*] --> Unstructured
    Unstructured --> Structured: bound to work
    Unstructured --> Done: answered or closed
    Structured --> Unstructured: about other work
    Structured --> Done: accepted, parked or dropped
    Done --> [*]
```

| State | Done when | Next | On failure | Gate |
|---|---|---|---|---|
| Unstructured | The request is answered, or matched to an issue | `Structured`, or `Done` | Unstructured again, max 2 | no |
| Structured | The operator accepted the work, or parked or dropped it | `Done`, or `Unstructured` | Stay in Structured | yes |
| Done | The result is on the issue, if there is one, and the tally is written | `[*]` | Retry, max 2, then give the operator the unfiled list | no |

`Unstructured` is run by `flow-unstructured`, `Structured` by `flow-structured`. At `Done`, run
`flow-close-tally`.

## Rules that go with the machine

- **Every message is bound.** Most stay where they are. One about other work goes back to Unstructured.
- **Show the next moves** at every wait: the transitions that leave the state.
- **Only listed transitions are valid.** Asked for another, say why not and list the valid ones. The operator
  can overrule; then record the forced move as a high-priority sub-issue of the flow's tracking issue,
  `nabil-becker/the-stockroom#214`, and carry on.
- **Stage line.** On each state change and every 5th reply, write the state, the step, the issue and what is
  next, such as `Stage: Plan › Target · #214 · next: check what passes today`.
- **Share the steering.** Propose the next move, re-orient after a gap, and name drift.
- **Checkpoints and forks.** With several open decisions, recommend a way through them. A decision fork hands
  its rulings back and never moves the parent's state.
- **Keep state in files**, so a fresh session can pick it up. Work shows on its issue.
- **Self-loops** such as lookups, stake notes and board updates do not change the state.

## Measure

Times the operator was needed per target; corrections by the operator.
