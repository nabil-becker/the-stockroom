# Session flow: reference

The longer version of section 4 of [`personal/nabil/instructions/AGENTS.md`](../AGENTS.md). Issue numbers are in
`nabil-becker/the-stockroom` and show where each rule came from. A bold number such as **16** is a
ruling on [#214](https://github.com/nabil-becker/the-stockroom/issues/214). The text beside each diagram says the same as the diagram, so you can skip it.

The first part is the conversation state machine. The second part, from "Explore or build" on, is
the older outline it refines: Explore is the explore session, and Plan, Build, Blocked and Review
make up a build session.

## Flow

The conversation moves through six states (**16**). Plan is a machine of its own, with five states.
Only Plan is nested for now (**18**). A checker reads the nesting flat: `Plan` stands for each of its
five states.

```mermaid
stateDiagram-v2
    [*] --> Explore: chat starts here
    [*] --> Plan: Claude Code starts here
    Explore --> Plan: operator picks work, issue in hand
    state Plan {
        [*] --> Scope
        Scope --> Current
        Current --> Target
        Target --> Intermediate
        Intermediate --> Backlog
        Current --> Scope: going back
        Target --> Scope: going back
        Intermediate --> Scope: going back
        Backlog --> Scope: going back
    }
    Backlog --> Build: operator says go (gate)
    Scope --> Build: all five Plan states on the issue, operator says go (gate)
    Build --> Review: PRs open, checks green
    Build --> Plan: going back
    Review --> Plan: operator asks for changes
    Review --> Done: operator accepts (gate)
    Plan --> Blocked: waits for something
    Build --> Blocked: waits for something
    Review --> Blocked: waits for something
    Blocked --> Plan: back to the Plan state it left
    Blocked --> Build: back to Build
    Blocked --> Review: back to Review
    Explore --> Done: closed
    Plan --> Done: parked or dropped
    Build --> Done: parked or dropped
    Review --> Done: parked or dropped
    Blocked --> Done: parked or dropped
    Done --> [*]
```

**Gate** is `yes` when a way out of the state needs the operator's go. There are only two hard gates:
Plan to Build, and Review to Done (**3**). The agent takes every other transition itself, once the
ruling it rests on is recorded.

| State | Done when | Next | On failure | Gate |
|---|---|---|---|---|
| `Explore` | The operator picks something to build, or closes the talk | `Scope` (Plan starts there), or `Done` | Stay in `Explore` | no |
| `Scope` | The issue states the goal and what is in and out of scope | `Current`, or `Build` when the issue already holds all five Plan states | `Blocked` | yes |
| `Current` | The issue describes how things are today, with the sources it rests on | `Target` | `Blocked` | no |
| `Target` | The issue describes how things should be: decided changes only | `Intermediate` | `Blocked` | no |
| `Intermediate` | The issue lists the steps from current to target, in order | `Backlog` | `Blocked` | no |
| `Backlog` | Each step is a sub-issue under the issue, in Todo | `Build` | `Blocked` | yes |
| `Build` | Each sub-issue has a PR with green checks | `Review` | `Blocked` | no |
| `Blocked` | What it waits for has arrived | The state it came from | Stay in `Blocked` | no |
| `Review` | The operator accepts the work, or asks for changes | `Done`, or `Scope` (Plan restarts there) | `Blocked` | yes |
| `Done` | The issue shows the result: delivered, parked or dropped | `[*]` | none | no |

## Top-level transitions

| From | To | Who moves it | When |
|---|---|---|---|
| start | `Explore` | Agent | A chat starts. Explore is the default (**12**). |
| start | `Plan` | Agent | A Claude Code session starts (**12**). |
| `Explore` | `Plan` | Agent, on the operator's pick | The operator picks something to build. Work starts with an issue (**9**). If there is none, the agent opens a placeholder in the repo the work is in, or in `the-boardroom` when there is no repo (**10**), the way that repo's rules say (**28**). |
| `Plan` | `Build` | Operator (gate) | From `Backlog`, when the operator says go. From `Scope`, only when the issue already holds all five Plan states; the agent shows which are present (**15**). |
| `Build` | `Review` | Agent | The PRs are open and their checks are green. |
| `Build` | `Plan` | Agent | Going back. Plan restarts at `Scope` (**20**). |
| `Review` | `Done` | Operator (gate) | The operator accepts the work (**3**). |
| `Review` | `Plan` | Agent, on the operator's ruling | The operator asks for changes. Plan restarts at `Scope` (**20**). |
| any Plan state, `Build`, `Review` | `Blocked` | Agent | The work waits for a decision, access or another change. If the agent cannot start on the issue yet, for example because the repo's rules have not let it start, the state is `Blocked` (**28**, **21**). |
| `Blocked` | the state it came from | Agent | What it waited for has arrived. `Blocked` returns nowhere else (**21**). |
| any state | `Done` | Agent, on the operator's ruling | Delivered, parked or dropped (**19**). |

## Transitions inside Plan

| From | To | Who moves it | When |
|---|---|---|---|
| start | `Scope` | Agent | Plan is entered, and every time it restarts. |
| `Scope` | `Current` | Agent | The goal and the scope are on the issue. |
| `Current` | `Target` | Agent | Today's state is on the issue. |
| `Target` | `Intermediate` | Agent | The decided target is on the issue. |
| `Intermediate` | `Backlog` | Agent | The steps are on the issue, in order. |
| `Current`, `Target`, `Intermediate`, `Backlog` | `Scope` | Agent | Going back. Plan always restarts at `Scope` and walks forward, confirming at each state what still holds (**20**). |

## Rules that go with the machine

- **Only listed transitions are valid.** Asked for any other, the agent refuses, says why, and lists
  the valid ones from the current state (**23**). The operator can overrule. The agent then opens a
  high-priority sub-issue of [#214](https://github.com/nabil-becker/the-stockroom/issues/214) that records the forced transition, to be fixed as a fast
  follow (**24**), and carries on under the forced transition (**25**).
- **Self-loops do not change the state.** Lookups, stake notes, decision forks and board updates
  happen inside the current state (**22**).
- **The agent shares the steering.** It proposes the next transition, re-orients the operator after a
  gap, and names drift, offering to park it or fork it into its own session (**26**).
- **Stage line.** On every state change, and on every 5th reply, the agent writes one line that names
  the state, the nested state and the issue, then the next step (**4**, **11**, **17**). For example:
  `Stage: Plan › Target · #214 · next: list the steps`.
- **Checkpoints.** With several open decisions, the agent recommends a way through them: one at a
  time in a set order, in clusters, or with a decision fork per cluster (**30**). The reply codes are
  y, n, r and d (discuss) (**33**); section 1 of `AGENTS.md` holds the rest of the decision rules
  (**34**).
- **Decision forks close the loop.** A fork hands its rulings back. The parent session records them.
  A fork never moves the parent's state (**31**).
- **Workers are free.** Spinning off subagents or workers is the agent's choice and sits outside the
  machine (**32**).

## Tracking on the issue

- The machine runs at two levels: the issue, and its sub-issues. It does not depend on any repo's
  `CONTRIBUTING.md`, which sets that repo's Status values (**7**).
- Work in progress is visible on the issue (**27**). Work in Plan or Build shows on the issue. A
  sub-issue in Build shows as in progress. A `Blocked` issue says what it waits for. A `Done` issue
  shows the result.

## Where this lives

The full machine lives here, in this reference. Section 4 of `AGENTS.md` holds its short form (**5**).
The Skills CI is to check the diagram for dead ends: states that cannot be reached, have no exit, or
have no path to the end (**6**).

## Explore or build

```mermaid
flowchart TD
    start([Session starts]) --> kind{Explore or build?}
    kind -->|Explore| explore[Talk and research]
    kind -->|Build| build[Work in an environment, with subagents]
    explore --> goal[State the goal]
    build --> goal
    goal --> work[Work on the goal]
    work --> event{What comes up?}
    event -->|Talk drifts| remind[Remind the operator of the goal]
    event -->|Small side finding| park[Park it]
    event -->|Side topic needs real work| fork[Suggest a fork into its own session]
    event -->|Natural break| fresh[Suggest a fresh session]
    event -->|Operator is closing| close([Review for friction and file it])
    remind --> work
    park --> work
    fork --> work
```

## Each branch in one sentence

- **Explore:** you talk and research with the operator
  ([#182](https://github.com/nabil-becker/the-stockroom/issues/182)).
- **Build:** you work in an environment, follow a flow, and finish with a hand-off
  ([#182](https://github.com/nabil-becker/the-stockroom/issues/182)).
- **Talk drifts:** remind the operator of the goal and help them get back to it
  ([#144](https://github.com/nabil-becker/the-stockroom/issues/144)).
- **Small side finding:** park it as a Backlog issue or a line in your report, and keep the plan
  ([#151](https://github.com/nabil-becker/the-stockroom/issues/151)).
- **Side topic needs real work:** suggest forking it into its own session, and stay on this task
  ([#111](https://github.com/nabil-becker/the-stockroom/issues/111)).
- **Natural break:** suggest closing this piece of work and starting a fresh session
  ([#179](https://github.com/nabil-becker/the-stockroom/issues/179)).
- **Operator is closing:** follow section 5 of `AGENTS.md`.

## In both kinds of session

- State the goal at the start and again at each stopping point.
- Keep state in files, not only in the conversation, so a fresh session can pick it up.
- Keep one task per session. Later tools read the finished session for memory, and one clean task is
  easier to read.

## In a build session

Give any job of more than a few commands to a subagent
([#162](https://github.com/nabil-becker/the-stockroom/issues/162)). The main session does this:

1. Plan the work and keep the decisions.
2. Brief each subagent: the documents it must follow, the scope, and what not to do. List the
   commands that are off limits, such as force-push, deleting, and using the operator's credentials.
3. Check each report against the live source.
4. Give the operator one summary.
