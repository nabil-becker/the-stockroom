---
name: flow-unstructured
description: "Works out what is being asked and categorises it: parse, then bind. Use on any new request before doing work on it."
metadata:
  version: "0.1.0"
  tier: state-machine
---

# Unstructured

The request is the target, even a rough one. Do not stay here: if it is clear, bind it and go.

## Flow

```mermaid
stateDiagram-v2
    [*] --> Parse
    Parse --> Bind
    Bind --> Parse: not sure, ask
    Bind --> [*]
```

| State | Done when | Next | On failure | Gate |
|---|---|---|---|---|
| Parse | The request is restated in one line, as a target | `Bind` | Ask one question, max 2, then `Bind` on a stated best guess | no |
| Bind | It has one label: answer now, new work, or known work with its issue | `[*]` | `Parse`, max 1, then treat it as new work | no |

The operator may ramble. Let them, pick out the points, and bring the session back to the goal.

Known work resumes where its issue says. It resumes in Build only if the go is on the issue.

## Measure

Questions asked before binding; bindings the operator corrected.
