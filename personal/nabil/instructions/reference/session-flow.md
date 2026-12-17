# Session flow: reference

The longer version of section 4 of [`personal/nabil/instructions/AGENTS.md`](../AGENTS.md). Issue numbers are in
`nabil-becker/the-stockroom` and show where each rule came from. The sentences below the diagram say
the same as the diagram, so you can skip it.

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
