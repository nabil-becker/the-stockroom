---
name: pr-lifecycle
description: "Checklist for the GitHub task/PR lifecycle: worktree and branch, small PR with a conventional title, local validation, opening the PR, watching CI, the agent merge and ready-for-review policy, and cleanup afterwards. Use when starting, opening, fixing, merging or finishing a change in a GitHub repository. Repo-specific steps for nabil-becker/the-stockroom are in references/the-stockroom.md."
metadata:
  version: "1.1.1"
  tier: state-machine
  runs: job
---

# PR lifecycle

The owner works from a phone: small PRs, short descriptions.
In `nabil-becker/the-stockroom`, also read [references/the-stockroom.md](references/the-stockroom.md).

## Flow

Work through the states without asking, and stop only at a gate. Anything this table does not cover
is a gate too: go to `Stuck`. The numbered sections below say how to do each state.
If a branch or PR already exists, start at the first state whose check does not hold.

```mermaid
stateDiagram-v2
    [*] --> Branch
    Branch --> Change
    Change --> Validate
    Validate --> Open
    Validate --> Change: fails
    Open --> CI
    CI --> Change: fails
    CI --> Merge: green, agent may merge
    CI --> MergeGate: green, slow lane
    MergeGate --> CleanUp: operator merged
    MergeGate --> Change: operator asks for changes
    Merge --> CleanUp
    Merge --> CI: refused
    CleanUp --> [*]
    Branch --> Stuck: retry limit
    Change --> Stuck: retry limit
    Validate --> Stuck: retry limit
    Open --> Stuck: retry limit
    CI --> Stuck: retry limit
    Merge --> Stuck: retry limit
    CleanUp --> Stuck: retry limit
    Stuck --> Change: operator answers
```

| State | Done when | Next | On failure | Gate |
|---|---|---|---|---|
| `Branch` | `git status -sb` in the new worktree names the new branch | `Change` | `Branch`, max 2, then `Stuck` | no |
| `Change` | `git status --short` is empty and `git log origin/main..` lists the commit | `Validate` | `Change`, max 2, then `Stuck` | no |
| `Validate` | The check exits 0, or fails the same way on `origin/main` and the PR says so | `Open` | `Change`, max 3, then `Stuck` | no |
| `Open` | `gh pr view --json headRefOid` gives the same commit as `git rev-parse HEAD` | `CI` | `Open`, max 2, then `Stuck` | no |
| `CI` | `gh pr checks <n> --watch` exits 0, or the repo has no `.github/workflows` | `MergeGate` for a slow-lane PR, else `Merge` | `Change`, max 3, then `Stuck` | no |
| `MergeGate` | `gh pr view --json state` says `MERGED`, or the operator asks for changes | `CleanUp` when merged, `Change` when changes are asked for | stay and wait | yes |
| `Merge` | `gh pr view --json state` says `MERGED` | `CleanUp` | `CI`, max 2, then `Stuck` | no |
| `CleanUp` | `git worktree list` and `git branch` no longer show the branch, and the report lists each follow-up the repo reference names as done or pending | `[*]` | `CleanUp`, max 2, then `Stuck` | no |
| `Stuck` | The operator answers | The state the operator names, else `Change` | stay and wait | yes |

**Slow lane:** the PR adds or changes a rule, the repo's rules keep its merge for the operator, or the
operator said not to merge. If you cannot tell, treat it as slow lane.

**At a gate,** say which state you stopped in, the PR link, what you tried with the last error, and
the one thing you need. At `MergeGate`, first mark the PR ready for review.

## 1. Branch in a worktree (`Branch`)

- `git fetch origin`, then
  `git worktree add -b <type>/<topic> ~/.worktrees/<repo>-<topic> origin/main`.
- Work only there. `/tmp` is wiped on container restart. Put worktrees where the repo reference says
  persists (default `~/.worktrees`; in a Coder workspace only `/workspaces` survives).

## 2. Change (`Change`)

- One concern per PR. Reference ADRs by number; do not restate them.
- Conventional commit titles: `feat(scope): ...`, `fix(scope): ...`, `chore(...)`,
  `docs(adr): ...`.
- End each commit message with the attribution line your harness gives. With none, use
  `Co-authored-by: Copilot <223556219+Copilot@users.noreply.github.com>`.

## 3. Validate locally (`Validate`)

- Run the smallest command that covers the change (one test, one linter), then widen only if needed.
- Note pre-existing failures in the PR instead of hiding them.

## 4. Push and open (`Open`)

- If `git`/`gh` auth fails, fix auth first (see the repo reference); do not work around it.
- `gh pr create --draft` with a short body: what, order of steps if any, what is not done. Without
  `--draft` the PR opens ready for review, so leave it out only when step 6 already holds.

## 5. Watch CI (`CI`)

- `gh pr checks <n> --watch`. On failure: `gh run view --job <id> --log-failed`, fix on the branch.
- "No checks reported" just after a push: wait a minute and run it again. If the repo has no
  `.github/workflows`, the state is done.
- Failure already on `main`: fix it in a separate small PR, merge it, then `gh pr update-branch`.
- Avoid pointless reruns (free on public repos, paid on private ones).

## 6. Merge policy (owner's rules) (`MergeGate`, `Merge`)

- **Agent may merge its own PR** once all required checks pass: squash merge, delete branch.
  Exception: a slow-lane PR (see Flow). The owner merges it.
- **"Ready for review" (not draft) means the owner may merge as-is.** Mark ready only when CI is
  green and nothing is left for the agent. Otherwise keep it draft and say what is pending.

## 7. After merge (`CleanUp`)

- First run `gh pr view --json state` and check it says `MERGED`, even when the operator says it is
  merged.
- Pull `main`, then remove only what still exists: `gh pr merge --delete-branch` and a repo with
  delete-branch-on-merge already remove the remote branch, and `--delete-branch` also the local branch
  and worktree. `git worktree prune`; `git worktree list` and `git branch --list <branch>` show what is
  left; then `git worktree remove <path>` and `git branch -d <branch>`. A branch already gone counts as
  done: run the steps one by one, never chained with `&&`. If `-d` refuses after a squash merge, use
  `-D`: `MERGED` is already checked.
- Do any follow-up the repo reference names (releases, pin bumps).

## Improving this skill

This skill is the single source of truth for the flow. When you hit friction or a deviation (a
failed step, a workaround, a rule the owner states), propose a small PR that updates this skill,
or note it in the PR description. Put repo-specific findings in that repo's reference file.
