---
name: liz-chronicle
description: "Mine session transcripts (this one, and past ones across harnesses) for friction, corrections, repeated asks and recurring workflows, and file each as a sub-issue of the open story, tagged with the artifact it feeds, so the story's artifacts (AGENTS.md-style doc, prompt, lexicon, CONTRIBUTING.md, skills) are built from real use. Use when the operator says \"chronicle\", \"mine my sessions\", \"process mine\", \"learn from this session\", \"improve from this chat\", or at the end of work on a story such as nabil-becker/the-stockroom#73. Harness-agnostic: works without a `chronicle` command."
allowed-tools: Read, Grep, Glob, Bash
metadata:
  version: "2.0.0"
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

## 2. Mine

Two scopes; start with the session, widen when the operator asks (or the story
needs patterns, not one-offs). Method, sources per harness and the event-log
shape are in [reference/mining.md](reference/mining.md).

**This session.** List each concrete friction point:
- a workaround (env var set by hand, scratch script, one-off install, a flag
  you had to discover);
- a command or tool that failed, was missing or behaved unexpectedly;
- a wrong assumption you corrected (stale URL, wrong path, version);
- something the operator had to explain that the repo could have told you;
- a correction: the operator redirected or rejected your output.

**Across sessions (process mining).** Turn transcripts into an event log
(case = session, activity = normalized step, time), then look for what one
session can't show: the common path and its variants, loops (retry, rework),
corrections that repeat, asks repeated across sessions, command sequences used
the same way every time (a skill candidate), and long waits between steps.
Index transcripts, never read whole files; they hold secrets, so raw text stays
local and only sanitized paraphrase goes into an issue.

For each finding, one line of root cause and the artifact it feeds
(`feeds: <artifact>`, as listed in the story; `none yet` if no artifact fits,
which is a candidate for a new one). A finding is filed only if it recurs or
will; drop one-offs and anything already tracked (search the story's
sub-issues first). Verify every fact (path, version, URL) against the live
source before it goes into an issue or an artifact: stale snapshots are how
artifacts rot.

## 3. File

One sub-issue per item, opened in Backlog under the story, no secrets or
personal details:

```sh
gh issue create -R <owner>/<repo> --title "<target>: <what>" --label agent_source --body "<body>"
gh api repos/<owner>/<repo>/issues/<story>/sub_issues -F sub_issue_id=$(gh api repos/<owner>/<repo>/issues/<new> --jq .id)
```

Body: `target` (file, skill or tool), `feeds` (the artifact's sub-issue),
`kind` (as in `liz-friction`, or `pattern` for a mined recurrence), `cost`
(time or dollars), `what`, `evidence` (how many sessions, how often; no
transcript text), optional `suggestion`. Comment `feeds: #<artifact>` on the artifact's sub-issue too. Off-topic items that don't
belong to the story become plain Backlog issues; never follow them.

Without `gh` or access, print the list for the operator and stop.

## 4. Close out

Report a short table: friction, feeds artifact, sub-issue, plus which
artifacts still have no friction. List anything
deliberately not filed and why. Fix nothing in this pass.
