---
name: liz-chronicle
description: "Cap off a session with a loop of passes (friction, open items, workflows, patterns) over its transcript, and file each finding as a sub-issue of the artifact tracker it feeds, under the open story, so the story's artifacts (AGENTS.md-style doc, prompt, lexicon, CONTRIBUTING.md, skills) are built from real use. Use when the operator says \"chronicle\", \"mine my sessions\", \"process mine\", \"learn from this session\", \"improve from this chat\", or at the end of work on a story such as nabil-becker/the-stockroom#73. Harness-agnostic: works without a `chronicle` command."
allowed-tools: Read, Grep, Glob, Bash
metadata:
  version: "2.5.0"
  tier: state-machine
  runs: job
  uses: "liz-friction"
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

## Flow

Work through the states without asking, and stop only at the gate, `Stuck`. Anything this table does
not cover goes to `Stuck` too. The numbered sections below say how to do each state.

```mermaid
stateDiagram-v2
    [*] --> FindStory
    FindStory --> Stakes
    Stakes --> Friction
    Friction --> OpenItems
    OpenItems --> Workflows
    Workflows --> Patterns
    Patterns --> Friction: something new, round 1 only
    Patterns --> File
    File --> Brief
    Brief --> Report
    Report --> [*]
    FindStory --> Stuck: retry limit
    Stakes --> Stuck: retry limit
    Friction --> Stuck: retry limit
    OpenItems --> Stuck: retry limit
    Workflows --> Stuck: retry limit
    Patterns --> Stuck: retry limit
    File --> Stuck: retry limit, or no gh or access
    Brief --> Stuck: retry limit
    Report --> Stuck: retry limit
    Stuck --> FindStory: operator answers
    Stuck --> [*]: operator ends the run
```

| State | Done when | Next | On failure | Gate |
|---|---|---|---|---|
| `FindStory` | The findings list has the line `story: <number>` or `story: none` | `Stakes` | `FindStory`, max 2, then `Stuck` | no |
| `Stakes` | The list has a `Stakes` section: one line per stake note of this session, or `none` and why, plus `other sessions: <count>` | `Friction` | `Stakes`, max 2, then `Stuck` | no |
| `Friction` | The list has a `Friction` section for this round, complete as defined below | `OpenItems` | `Friction`, max 2, then `Stuck` | no |
| `OpenItems` | The list has an `OpenItems` section for this round, complete as defined below | `Workflows` | `OpenItems`, max 2, then `Stuck` | no |
| `Workflows` | The list has a `Workflows` section for this round, complete as defined below | `Patterns` | `Workflows`, max 2, then `Stuck` | no |
| `Patterns` | The list has a `Patterns` section for this round, complete as defined below | `Friction` if this is round 1 and a later pass exposed something new, else `File` | `Patterns`, max 2, then `Stuck` | no |
| `File` | Every finding and every stake note has the lines `File` adds (below), the sub-issues command in section 4 lists every number marked `sub-issue` under its parent, and each processed note file is in `done/` | `Brief` | `File`, max 2, then `Stuck`; with no gh or access, `Stuck` at once | no |
| `Brief` | The list has a `brief:` link for every artifact named in a `feeds:`, or `brief: none` when no artifact is named | `Report` | `Brief`, max 2, then `Stuck` | no |
| `Report` | The report has a row for every finding in the list, lists every stake note with its outcome and the other-sessions count, and names the artifacts with no evidence, or says none | `[*]` | `Report`, max 2, then `Stuck` | no |
| `Stuck` | The operator answers | The state the operator names, `[*]` if they end the run, else `FindStory` | stay and wait | yes |

**The findings list** is one scratch file for this session, outside the repo. Paraphrase only: no
secrets or personal details.

- Each pass adds a section named after its state and round, such as `Friction, round 1`. It is
  complete when every finding in it has a root cause and a `feeds:`, or when it holds only `none`.
- `Stakes` lists each stake note: where it came from (`transcript` or the file name) and a paraphrase.
  `File` adds its `outcome:`, the finding it became or `not filed: <why>`.
- `File` adds an `issue:` line to each finding: `#<n> sub-issue of #<parent>`, `#<n> backlog`, `hand-off`, or
  `not filed: <why>`. A filed finding that feeds an artifact also gets a `comment:` line, the link of
  its `feeds:` comment. `feeds: none yet` names no artifact.
- After `Stuck`, skip each state whose check already holds.

**At `Stuck`,** report the state you stopped in, what you tried, the last error, the one thing you
need, and the findings not yet filed. Print those findings in full.

## 1. Find the story (`FindStory`)

The story is the issue the operator named, else the open `story` issue the
session worked under. None found: never ask and never invent one; file plain Backlog issues and say so in the report. Read its
artifact checklist now: it is what each item below is filed against. The story's description names
each artifact's tracker issue (on #73: #104 AGENTS.md-style doc, #105 default prompt, #106 Lexicon, and
so on).

Without `gh` or access, record the story the session names, else `none`, and
still run the passes, so that `Stuck` has findings to print.

## 2. Gather stake notes (`Stakes`)

A stake note is a note the operator saved during the session for its close. Gather both kinds:

- **Transcript:** each operator message that starts with "stake".
- **Files:** this session's open notes, `$STAKE_DIR/<session>/*.json` (not `done/`). `$STAKE_DIR`
  defaults to `/workspaces/.state/stake`. The session is `$CLAUDE_CODE_SESSION_ID`, else
  `$COPILOT_SESSION_ID`, else `no-session`. Each file is `{"v":1,"at","session","cwd","text"}`; the
  note is `text`. `stake --list` prints the same notes.

A note found both ways counts once. If the folder is missing, there are no note files: say so in the
report. Count the open notes of other sessions for the report; never process them.

Each stake note is a candidate finding: run it through the passes like any other. Most are friction;
some are open items or patterns. Paraphrase; no secrets or personal details. A one-off note still
gets `not filed: <why>`; never drop one silently.

## 3. Run the passes (`Friction`, `OpenItems`, `Workflows`, `Patterns`, `Brief`)

**This is the last act of a session: the operator runs it, then closes the
session.** Stop only at the gate, `Stuck`. For everything the flow covers, never
prompt, never stop between passes, never wait for an answer; decide, do the work
and report at the end. Scope is **this session**. Run passes 1-4 in order, then
file (section 4), then run pass 5. Each has one question and one kind of output;
a pass that finds nothing says so in the report. How to read the transcript (and
a light event-log method for long sessions) is in
[reference/mining.md](reference/mining.md).

| # | Pass | Asks | Output |
|---|---|---|---|
| 1 | **Friction** | Where did work stall, fail or need a workaround? | Backlog sub-issues, `kind` per `liz-friction` |
| 2 | **Open items** | What is unfinished, deferred, promised or parked? | A todo list; each to an issue or the hand-off |
| 3 | **Workflows** | Which sequence of steps would be run again the same way? | Skill / task / script candidates |
| 4 | **Patterns** | What did the operator correct, re-explain or prefer? | Rules for the prompt, lexicon, AGENTS.md-style doc, CONTRIBUTING.md |
| 5 | **Brief** | Which artifacts now have evidence from 1-4? | A self-contained brief, as a comment on each artifact's sub-issue |

Pass 1 is strictly friction; keep the other passes' material out of it.
Friction items: a workaround (env var set by hand, scratch script, one-off
install, a flag you had to discover); a command or tool that failed, was missing
or behaved unexpectedly; a wrong assumption you corrected (stale URL, wrong
path, version); something the operator had to explain that the repo could have
told you.

For every finding, one line of root cause and `feeds: <artifact>` (as listed in
the story; `none yet` if no artifact fits, which is a candidate for a new one).
Count repeats; don't drop them. First search the sub-issues of the story and
of its trackers, open and closed. If an open issue matches, comment the new
evidence on it. If a one-off closed as not planned matches, reopen it
(`gh issue reopen`) and comment the new case; don't file a new one. That is how
a one-off becomes a pattern. A first-time finding that looks like a one-off is
still filed, then closed as not planned (`gh issue close --reason "not planned"`),
so it stays linked under its tracker for a later session to find. Verify every
fact (path, version, URL) against the live source before it goes into an issue
or an artifact. Repeat 1-4 once if a later pass exposed something new; then go
on to `File`.

**Pass 5, the brief,** runs after `File`, because it links to the filed
sub-issues. The next agent starts cold, so each brief stands alone:
the artifact's goal in two lines, the evidence (links to the filed sub-issues
and what happened, as paraphrase), a proposed outline or first section, open
decisions with a recommendation each, the repo, branch and validation to use,
and the traps hit this session. Open items from pass 2 go into the hand-off
report with owner and next step.

## 4. File (`File`)

One sub-issue per item (passes 1, 3, 4; pass 2 items go to the hand-off or their own issue), opened in Backlog, no secrets or
personal details. Its parent is the tracker it feeds, as named in the story's description, not the
story. A finding that feeds several trackers goes under the first one in its `feeds:` line. Only a
finding that feeds no artifact yet (`feeds: none yet`: a `Tooling gap:`, `workflow candidate:` or
`<skill-name>:` finding) goes directly under the story.

```sh
gh issue create -R <owner>/<repo> --title "<target>: <what>" --label agent_source --body "<body>"
gh api repos/<owner>/<repo>/issues/<parent>/sub_issues -F sub_issue_id=$(gh api repos/<owner>/<repo>/issues/<new> --jq .id)
```

Body: `target` (file, skill or tool), `feeds` (the artifact's sub-issue),
`kind` (as in `liz-friction`, or `pattern` / `workflow` / `open-item` from
passes 2-4), `pass`, `cost` (time or dollars), `what`, optional `suggestion`. Comment `feeds: #<artifact>` on the artifact's sub-issue too. Off-topic items that don't
belong to the story become plain Backlog issues; never follow them.

Write the `issue:` line as soon as an issue exists. On a retry, create
only the issues, sub-issue links and comments that are missing. Then check the
sub-issues of each parent you filed under (skip this when the story is `none`):

```sh
gh api --paginate repos/<owner>/<repo>/issues/<parent>/sub_issues --jq '.[].number'
```

Each parent (the story or a tracker) is groomed on its own when it passes about 80 sub-issues, as the
story's description says. A finding under the story that now has a tracker moves there:

```sh
gh api -X POST repos/<owner>/<repo>/issues/<tracker>/sub_issues -F sub_issue_id=<id> -F replace_parent=true
```

Then move each processed note file into `done/` with the same name. Never delete one. A note not
processed (the run stopped at `Stuck`) stays open.

```sh
mkdir -p "$STAKE_DIR/<session>/done" && mv "$STAKE_DIR/<session>/<name>.json" "$STAKE_DIR/<session>/done/"
```

Without `gh` or access, go to `Stuck`: it prints the list for the operator.

## 5. Close out (`Report`)

Report a short table: finding, pass, feeds artifact, sub-issue, plus which
artifacts still have no evidence and the candidate skills. List anything
deliberately not filed and why. List every stake note with its outcome, and the count of open notes
from other sessions, or say there are none. Fix and build nothing: the briefs are for the next agent.
