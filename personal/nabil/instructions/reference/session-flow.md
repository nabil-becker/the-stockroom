# Session flow: reference

The longer version of section 4 of [`personal/nabil/instructions/AGENTS.md`](../AGENTS.md). This page is the map.
**The rules live in the skills**, so each can change on its own.

## Flow

The whole machine in one picture. Each box is run by the skill of the same name.

```mermaid
stateDiagram-v2
    [*] --> Unstructured: every session starts here
    state Unstructured {
        [*] --> Parse
        Parse --> Bind
        Bind --> Parse: not sure, ask
        Bind --> [*]
    }
    Unstructured --> Done: answered or closed
    Unstructured --> Structured: bound to work
    state Structured {
        [*] --> Plan
        state Plan {
            [*] --> Target
            Target --> Today
            Today --> Steps
            Steps --> Target: target does not hold up
            Steps --> [*]
        }
        Plan --> Build: operator says go, or low impact (gate)
        state Build {
            [*] --> Test
            Test --> Make
            Make --> Prove
            Prove --> Make: a test fails
            Prove --> [*]
        }
        Build --> Review: working prototype
        Build --> Plan: target is wrong
        Review --> Build: an example is not met
        Review --> Plan: operator wants something new
        Plan --> Blocked: cannot move
        Build --> Blocked: cannot move
        Blocked --> Plan: back where it left
        Blocked --> Build: back where it left
    }
    Review --> Done: operator accepts (gate)
    Structured --> Unstructured: message is about other work
    Structured --> Done: parked or dropped
    Done --> [*]
```

## Switching topics

The operator needs help with context switching.

- On every topic change, re-orient in one line: where we were, and where we are going.
- Never mix two purposes in one step. Why: a proposal to try new diagram types on a real work topic
  was rejected, because it mixed reviewing diagrams with working a separate topic
  ([#459](https://github.com/nabil-becker/the-stockroom/issues/459)).

## The skills

| Tier | Skill | What it holds |
|---|---|---|
| State machine | `flow-session` | The three parts, and the rules that go with the machine |
| State machine | `flow-unstructured` | Parse and bind the request |
| State machine | `flow-structured` | Plan, build, blocked, review, and the go |
| State machine | `flow-plan` | Target, today, steps |
| State machine | `flow-build` | Test, make, prove |
| Experience | `flow-plan-go`, `flow-blocked-ask`, `flow-review-next` | What you see at each stop |
| Transition | `flow-example-to-check`, `flow-seal-check`, `flow-close-tally` | The workflow of one move |
| Primitive | `flow-tally-record`, `flow-regression-test`, `flow-seal-record`, `flow-low-impact` | One rule each |

## History

The numbers in bold are rulings on [#214](https://github.com/nabil-becker/the-stockroom/issues/214). Rulings of
2026-12-23 replace the six states of **16**, the restart rule of **20** and the shortcut of **15**: Plan is three
steps, a missed example goes from Review straight to Build, and the operator gives one go per target.
