---
name: liz-chronicle
description: "Cap off a session with a loop of passes (friction, open items, workflows, patterns) over its transcript, and file each finding as a sub-issue of the open story, tagged with the artifact it feeds, so the story's artifacts (AGENTS.md-style doc, prompt, lexicon, CONTRIBUTING.md, skills) are built from real use. Use when the operator says \"chronicle\", \"mine my sessions\", \"process mine\", \"learn from this session\", \"improve from this chat\", or at the end of work on a story such as nabil-becker/the-stockroom#73. Harness-agnostic: works without a `chronicle` command."
allowed-tools: Read, Grep, Glob, Bash
metadata:
  version: "2.1.0"
---

# Chronicle

**The goal is the story's artifacts, not the friction.** A story such as
#73 lists the artifacts it wants (AGENTS.md-style doc, default prompt, lexicon,
CONTRIBUTING.md, and so on). Friction is the evidence each artifact is built
from, so every friction item is filed against the artifact it feeds. Filing
friction with no artifact in mind is the failure this skill exists to prevent.
Follows `CONTRIBUTING.md`; if the repo has its own `chronicle`, use it for
repo-local fixes and still file the sub-issues. See `liz-friction` for the
shape of one report.

## 1. Find the story

The story is the issue the operator named, else the open `story` issue the
session worked under. None found: ask once, and don't invent one. Read its
artifact checklist now: it is what each item below is filed against.

## 2. Run the passes

Scope is **this session**, nothing wider. Run the passes one at a time, in
order; each has one question and one kind of output. After each, give a few
lines (what it found, what it feeds), then ask whether to run the next pass,
redo this one, or stop. A pass that finds nothing says so and moves on. How to
read the transcript (and a light event-log method for long sessions) is in
[reference/mining.md](reference/mining.md).

| # | Pass | Asks | Output |
|---|---|---|---|
| 1 | **Friction** | Where did work stall, fail or need a workaround? | Backlog sub-issues, `kind` per `liz-friction` |
| 2 | **Open items** | What is unfinished, deferred, promised or parked? | A todo list; each to an issue or the hand-off |
| 3 | **Workflows** | Which sequence of steps would be run again the same way? | Skill / task / script candidates |
| 4 | **Patterns** | What did the operator correct, re-explain or prefer? | Rules for the prompt, lexicon, AGENTS.md-style doc, CONTRIBUTING.md |
| 5 | **Build** | Which artifact on the story can now take a first draft from 1-4? | A draft section or PR for that artifact (ask first) |

Pass 1 is strictly friction; keep the other passes' material out of it.
Friction items: a workaround (env var set by hand, scratch script, one-off
install, a flag you had to discover); a command or tool that failed, was missing
or behaved unexpectedly; a wrong assumption you corrected (stale URL, wrong
path, version); something the operator had to explain that the repo could have
told you.

For every finding, one line of root cause and `feeds: <artifact>` (as listed in
the story; `none yet` if no artifact fits, which is a candidate for a new one).
Drop one-offs that won't recur and anything already tracked (search the
story's sub-issues first). Verify every fact (path, version, URL) against the
live source before it goes into an issue or an artifact. A pass can loop
(1, 2, 3, 4, then 1 again on what the later passes exposed), but stop when a
pass finds nothing new.

## 3. File

One sub-issue per item (passes 1, 3, 4; pass 2 items go to the hand-off or their own issue), opened in Backlog under the story, no secrets or
personal details:

```sh
gh issue create -R <owner>/<repo> --title "<target>: <what>" --label agent_source --body "<body>"
gh api repos/<owner>/<repo>/issues/<story>/sub_issues -F sub_issue_id=$(gh api repos/<owner>/<repo>/issues/<new> --jq .id)
```

Body: `target` (file, skill or tool), `feeds` (the artifact's sub-issue),
`kind` (as in `liz-friction`, or `pattern` / `workflow` / `open-item` from
passes 2-4), `pass`, `cost` (time or dollars), `what`, optional `suggestion`. Comment `feeds: #<artifact>` on the artifact's sub-issue too. Off-topic items that don't
belong to the story become plain Backlog issues; never follow them.

Without `gh` or access, print the list for the operator and stop.

## 4. Close out

Report a short table: finding, pass, feeds artifact, sub-issue, plus which
artifacts still have no evidence and the candidate skills. List anything
deliberately not filed and why. Fix nothing in passes 1-4; pass 5 only on the
operator's go-ahead.
