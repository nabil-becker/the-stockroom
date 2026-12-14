---
name: chronicle-friction
description: Review the current session for friction (workarounds, retries, missing tools, wrong assumptions, things the operator had to explain) and file each as a sub-issue of the open story, so the repo's artifacts are built from real use. Use when the operator says "chronicle", "learn from this session", "improve from this chat", or at the end of work on a story such as nabil-becker/the-stockroom#73. Harness-agnostic: works without a `chronicle` command.
allowed-tools: Read, Grep, Glob, Bash
metadata:
  version: "1.0.0"
---

# Chronicle friction

Mine the session for friction and turn each real item into a Backlog sub-issue
of the story the work belongs to. The artifact that fixes it (AGENTS.md,
lexicon, CONTRIBUTING.md, a skill, devcontainer tooling) is built later from
that sub-issue, not written up front. Follows `CONTRIBUTING.md`; if the repo
has its own `chronicle`, use it for repo-local fixes and still file the
sub-issues. See also `liz-friction` for the shape of one report.

## 1. Find the story

The story is the issue the operator named, else the open `story` issue the
session worked under. None found: ask once, and don't invent one.

## 2. Mine the session

List each concrete friction point:
- a workaround (env var set by hand, scratch script, one-off install, a flag
  you had to discover);
- a command or tool that failed, was missing or behaved unexpectedly;
- a wrong assumption you corrected (stale URL, wrong path, version);
- something the operator had to explain that the repo could have told you.

For each, one line of root cause. Drop one-offs that won't recur and anything
already tracked (search the story's sub-issues first).

## 3. File

One sub-issue per item, opened in Backlog under the story, no secrets or
personal details:

```sh
gh issue create -R <owner>/<repo> --title "<target>: <what>" --label agent_source --body "<body>"
gh api repos/<owner>/<repo>/issues/<story>/sub_issues -F sub_issue_id=$(gh api repos/<owner>/<repo>/issues/<new> --jq .id)
```

Body: `target` (file, skill or tool), `kind` (as in `liz-friction`), `cost`
(time or dollars), `what`, optional `suggestion`. Off-topic items that don't
belong to the story become plain Backlog issues; never follow them.

Without `gh` or access, print the list for the operator and stop.

## 4. Close out

Report a short table: friction, root cause, sub-issue. List anything
deliberately not filed and why. Fix nothing in this pass.
