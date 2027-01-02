# Skills

The stockroom's skills use **onion architecture**: rings around a core, where dependencies only
point inward. Each ring is a **tier**.

| Tier | What it is | Written as | May use |
|---|---|---|---|
| **Experience** (outer) | How it meets a person: what they see, how they are asked, how they are spoken to | the skill's text | any tier |
| **State machine** | Where you are and which moves are allowed, for a job run start to finish | Mermaid `stateDiagram-v2` | state machine, transition, primitive |
| **Transition** | The workflow of one move: what to do first, what next, which primitive to call | BPMN | transition, primitive |
| **Primitive** (core) | One building block: one rule, standard or tool | the skill's text | primitive |

A skill that wraps one tool, such as `archify-artifact`, is a primitive, because other skills build
on it. Textbook onion architecture puts tools in the outer ring; only its dependency rule is used here.

"Tier" says what a skill does. "Layer" keeps its component-registry meaning (ADR-0063): who owns a
version of it.

## Why it is organised this way

This is not an application, but the organisation has a purpose. When you build, change or add a skill, these are
the principles to hold to.

| Principle | Why |
|---|---|
| **States are hooks.** Name where you are. | A state can start processes and raise events, which is what lets this scale. |
| **Do not rebuild what is underneath.** | A skill fluid and configurable enough recreates the harness or model it abstracts (the inner-platform effect). |
| **The request is the target.** Work backwards from examples. | Desired state is specification by example, as are tests, infrastructure as code and well-formed issues. |
| **Out of the loop.** The agent builds; the person critiques. | Iterating on a working prototype is how the MVP is reached. |
| **Always show the next moves.** | A known state has known ways out, so the person never has to guess. |
| **A process flow, not a security control.** | The harness does security. |
| **People over process.** Catch it, say why, ask. | A plain yes carries on. The catch builds trust that it will be caught next time, without stopping work. |
| **Stop outside understood ground**, and allow an exception. | Where the practice is not documented or certified, the flow may not be valid. The friction gets it fixed. |
| **Personalization is parameters.** | Another person changes the values, not the structure. |
| **Crawl, walk, run.** | Write the state down before building anything that reacts to it. |
| **Measure it.** Each skill says what can be tracked, and where that goes. | A metric is worthless without a flow that uses it, so name that flow too. Tracking is offered, not enforced, and values change only on a real signal. The destination is a setting, and is private. |

## Rules

1. A skill may use skills in its own tier or further in. It never reaches outward.
2. No loops: two skills never depend on each other, directly or through others.
3. Each `SKILL.md` declares its tier, and the skills it uses, in its front matter.
4. The index below lists every skill by tier.
5. A state-machine skill that runs a job start to finish follows the [flow contract](#flow-contract).

`task skills:check` enforces these, and CI runs it.

```yaml
metadata:
  version: "1.0.0"
  tier: experience
  uses: "liz-std-c4 archify-artifact"  # names separated by spaces; leave it out when there are none
```

**Use** means the skill tells the agent to use the other one. Naming a skill is not use:
`liz-std-c4` names `liz-view-c4` as its default view but does not need it. The check reads only
`uses`, so declare every real use there.

After changing a tier or a use, run `task skills:index`.

## Flow contract

The tiers say what a skill may use. The flow says the order it runs in, so the agent can work with
no human in the loop until it reaches a decision point.

A skill that runs a job start to finish, such as `pr-lifecycle`, declares `runs: job` under
`metadata:` and has a `## Flow` section: a Mermaid `stateDiagram-v2` and a table. A skill that does
one pass, such as `liz-view-c4`, needs neither. Every state in the table declares:

| Column | What it holds |
|---|---|
| **State** | Its name, the same as in the diagram |
| **Done when** | A check the agent can verify: a command or a fact, never a judgment |
| **Next** | The state to move to |
| **On failure** | The state to go back to and the retry limit, then the gate it reaches: `` `Change`, max 3, then `Stuck` `` |
| **Gate** | `yes` or `no`. At a gate the agent stops and asks the operator |

A retry limit counts the failures of that state in one run.

**Anything the flow does not cover is a gate.** The agent stops and asks; it never improvises.

A strict flow does not allow unattended runs. The operator rules on those one skill at a time.

`task skills:check` refuses a `runs: job` skill whose flow is missing or incomplete. It cannot tell
a check from a judgment, so review reads the "Done when" column.

## When to add a tier

Add one between the two only when a real case needs it:

- **Infra or system:** one group of primitives clearly builds on another, so the core splits in two.

## Personalization

Personalization is parameterization for people: the values a person sets, as parameters are the values a
program takes. It cuts across every tier and is not a tier.

1. It changes how a skill behaves, never its tier or what it may use.
2. Personalize experience skills freely and primitives rarely. The owner of a primitive locks the
   parts that must not change.
3. A personal skill (`personal/<name>/skills/`) still has a tier.

## Index

<!-- index:begin (generated by `task skills:index`; do not edit) -->

### Experience

| Skill | Uses |
|---|---|
| [`flow-blocked-ask`](../personal/nabil/skills/flow-blocked-ask/SKILL.md) | `flow-structured` |
| [`flow-plan-go`](../personal/nabil/skills/flow-plan-go/SKILL.md) | `flow-plan` |
| [`flow-review-next`](../personal/nabil/skills/flow-review-next/SKILL.md) | `flow-structured` |
| [`liz-analysis-package`](liz-analysis-package/SKILL.md) | - |
| [`liz-board`](liz-board/SKILL.md) | `archify-artifact`, `liz-publish`, `liz-view-c4`, `liz-view-data-flows`, `liz-view-data-model`, `liz-view-lifecycles`, `liz-view-network`, `liz-view-state`, `liz-view-workflows` |
| [`liz-support`](liz-support/SKILL.md) | `liz-friction` |
| [`liz-view-c4`](liz-view-c4/SKILL.md) | `liz-std-c4`, `archify-artifact` |
| [`liz-view-change-flow`](liz-view-change-flow/SKILL.md) | `liz-std-change-flow` |
| [`liz-view-data-flows`](liz-view-data-flows/SKILL.md) | `liz-std-data-flows`, `archify-artifact` |
| [`liz-view-data-model`](liz-view-data-model/SKILL.md) | `liz-std-data-model`, `archify-artifact` |
| [`liz-view-lifecycles`](liz-view-lifecycles/SKILL.md) | `liz-std-lifecycles`, `archify-artifact` |
| [`liz-view-network`](liz-view-network/SKILL.md) | `liz-std-network`, `archify-artifact` |
| [`liz-view-state`](liz-view-state/SKILL.md) | `liz-std-state`, `archify-artifact` |
| [`liz-view-workflows`](liz-view-workflows/SKILL.md) | `liz-std-workflows`, `archify-artifact` |
| [`teach-the-teacher`](../personal/nabil/skills/teach-the-teacher/SKILL.md) | `liz-board` |

### State machine

| Skill | Uses |
|---|---|
| [`flow-build`](../personal/nabil/skills/flow-build/SKILL.md) | `pr-lifecycle`, `flow-regression-test` |
| [`flow-plan`](../personal/nabil/skills/flow-plan/SKILL.md) | `flow-example-to-check`, `flow-seal-check` |
| [`flow-session`](../personal/nabil/skills/flow-session/SKILL.md) | `flow-unstructured`, `flow-structured`, `flow-close-tally` |
| [`flow-structured`](../personal/nabil/skills/flow-structured/SKILL.md) | `flow-plan`, `flow-build`, `flow-seal-check` |
| [`flow-unstructured`](../personal/nabil/skills/flow-unstructured/SKILL.md) | - |
| [`liz-chronicle`](liz-chronicle/SKILL.md) | `liz-friction` |
| [`liz-ledger-review`](liz-ledger-review/SKILL.md) | - |
| [`pr-lifecycle`](pr-lifecycle/SKILL.md) | - |

### Transition

| Skill | Uses |
|---|---|
| [`flow-close-tally`](../personal/nabil/skills/flow-close-tally/SKILL.md) | `flow-tally-record` |
| [`flow-example-to-check`](../personal/nabil/skills/flow-example-to-check/SKILL.md) | `flow-regression-test` |
| [`flow-seal-check`](../personal/nabil/skills/flow-seal-check/SKILL.md) | `flow-seal-record`, `flow-low-impact` |

### Primitive

| Skill | Uses |
|---|---|
| [`archify-artifact`](archify-artifact/SKILL.md) | - |
| [`chat-page`](chat-page/SKILL.md) | - |
| [`estate-adapter`](estate-adapter/SKILL.md) | - |
| [`flow-low-impact`](../personal/nabil/skills/flow-low-impact/SKILL.md) | - |
| [`flow-regression-test`](../personal/nabil/skills/flow-regression-test/SKILL.md) | - |
| [`flow-seal-record`](../personal/nabil/skills/flow-seal-record/SKILL.md) | - |
| [`flow-tally-record`](../personal/nabil/skills/flow-tally-record/SKILL.md) | - |
| [`liz-doc-control`](liz-doc-control/SKILL.md) | - |
| [`liz-friction`](liz-friction/SKILL.md) | - |
| [`liz-publish`](liz-publish/SKILL.md) | - |
| [`liz-std-c4`](liz-std-c4/SKILL.md) | - |
| [`liz-std-change-flow`](liz-std-change-flow/SKILL.md) | - |
| [`liz-std-data-flows`](liz-std-data-flows/SKILL.md) | `liz-doc-control` |
| [`liz-std-data-model`](liz-std-data-model/SKILL.md) | `liz-doc-control` |
| [`liz-std-lifecycles`](liz-std-lifecycles/SKILL.md) | `liz-doc-control` |
| [`liz-std-metamodel`](liz-std-metamodel/SKILL.md) | - |
| [`liz-std-network`](liz-std-network/SKILL.md) | `liz-doc-control` |
| [`liz-std-principles`](liz-std-principles/SKILL.md) | - |
| [`liz-std-state`](liz-std-state/SKILL.md) | `liz-doc-control` |
| [`liz-std-workflows`](liz-std-workflows/SKILL.md) | `liz-doc-control` |
| [`spigot`](spigot/SKILL.md) | - |
| [`workshop-node-access`](workshop-node-access/SKILL.md) | - |

<!-- index:end -->
