# Reading the session

Our own method, informed by open-source skill miners
(Sagart-cactus/skill-miner, hqhq1025/skill-optimizer). Scope is the current
session. Add scripts only once a step is repeated by hand three times.

## Where the transcript is

| Harness | Where |
|---|---|
| Copilot CLI | the session itself, `session_store_sql` (`turns`, `session_files`, `session_refs`), `~/.copilot/session-state/<id>/` (checkpoints, files) |
| Claude Code | `~/.claude/projects/<project>/*.jsonl` |
| Codex | `~/.codex/sessions/` |

Transcripts are big: index (turn, who, one-line gist) and read by range, not
whole. They echo secrets and personal context: an issue gets a paraphrase,
never a quote, URL, token or name.

## Light event log (long sessions)

One row per step: `turn`, `actor` (operator, agent, tool), `activity`,
`detail` (short label). Activities: `ask`, `plan`, `edit`, `run-command`,
`tool-error`, `retry`, `correction`, `explain`, `park`, `handoff`, `merge`.
A **correction** is an operator turn that rejects, redirects or re-explains the
previous output ("no", "I meant", "rebuild", "404", a pasted error).

## What each pass looks for

1. **Friction:** `tool-error` followed by `retry` or a workaround; any
   `run-command` you had to discover; a stale fact you corrected.
2. **Open items:** "later", "next", "parked", "TODO", questions left open,
   decisions deferred, PRs/issues left open, things the operator said to
   remember.
3. **Workflows:** a run of steps done in the same order twice or more (or that
   you'd do again next session): candidate skill, Taskfile target or script.
4. **Patterns:** repeated `correction`s and `explain`s: how answers should be
   shaped, terms and places to define, rules about process.
5. **Brief:** for each artifact with evidence from 1-4, write a standalone
   brief a new agent can start from (see SKILL.md).

## Finding to artifact

| Finding | Feeds |
|---|---|
| Re-explained term or place | Lexicon, AGENTS.md-style doc |
| Correction about how to answer | Default prompt (operator-style) |
| Process deviation, closing/merging rules | CONTRIBUTING.md, RELEASE.md |
| Repeated workflow | A new skill, or IMPROVE.md |
| Drift off topic, restarts, hand-offs | Session flow |
| Per-person preference | PERSONALIZE.md |
