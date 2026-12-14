# Mining transcripts

Our own method, informed by open-source skill miners
(Sagart-cactus/skill-miner, hqhq1025/skill-optimizer) but covering the
harnesses we use and feeding the story's artifacts. Add scripts here only once
a step is repeated by hand three times.

## Sources

| Harness | Where | Read with |
|---|---|---|
| Copilot CLI | session store (`session_store_sql`: `sessions`, `turns`, `session_files`, `session_refs`), `~/.copilot/session-state/<id>/` | SQL first, files for detail |
| Claude Code | `~/.claude/projects/<project>/*.jsonl` | `jq`/`grep`, by turn |
| Codex | `~/.codex/sessions/` | `jq`/`grep` |

Files run to tens of MB: index (session id, date, repo, first user message,
turn count), pick the sessions that matter, then read turns by range.

## Event log

One row per step: `case` (session id), `activity`, `timestamp`, `actor`
(operator, agent, tool), and `detail` (a short label, never raw text).
Normalize activities to a small set, e.g. `ask`, `plan`, `edit`, `run-command`,
`tool-error`, `retry`, `correction`, `explain`, `handoff`, `merge`.
Mark a **correction** when an operator turn rejects, redirects or re-explains
the previous agent output ("no", "I meant", "rebuild", "404", a pasted error).

## Questions to ask the log

- **Variants:** what is the usual path from ask to merge, and which sessions
  left it? Where, and why?
- **Loops:** which activity repeats (retry, rework)? A loop with a workaround
  at the end is friction.
- **Corrections:** same correction in 2+ sessions = a rule missing from the
  prompt or lexicon.
- **Repeated asks:** the same request across sessions = a skill or task
  candidate.
- **Standard sequences:** the same command run in the same order = a script,
  Taskfile target or skill.
- **Waits:** the longest gaps between steps and what the agent was doing.
- **Topology and traps:** facts the operator keeps re-explaining (names, paths,
  where things live) = lexicon or AGENTS.md; silent failures = a check.

Counts first (a spreadsheet or SQL is enough). Reach for PM4Py or a process
map only when volume makes the counts unreadable.

## From finding to artifact

| Finding | Feeds |
|---|---|
| Re-explained term or place | Lexicon, AGENTS.md-style doc |
| Repeated correction about how to answer | Default prompt (operator-style) |
| Process deviation, closing/merging rules | CONTRIBUTING.md, RELEASE.md |
| Repeated workflow or command sequence | A new skill, or IMPROVE.md |
| Drift off topic, restarts, hand-offs | Session flow |
| Per-person preference | PERSONALIZE.md |

## Privacy

Transcripts echo secrets and personal context. Mine locally; the issue gets a
paraphrase and a count (`evidence`), never a quote, URL, token or name.
