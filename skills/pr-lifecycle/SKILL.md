---
name: pr-lifecycle
description: "Checklist for the GitHub task/PR lifecycle: worktree and branch, small PR with a conventional title, local validation, opening the PR, watching CI, the agent merge and ready-for-review policy, and cleanup afterwards. Use when starting, opening, fixing, merging or finishing a change in a GitHub repository. Repo-specific steps for nabil-becker/the-stockroom are in references/the-stockroom.md."
metadata:
  version: "1.0.1"
  tier: experience
---

# PR lifecycle

The owner works from a phone: small PRs, short descriptions.
In `nabil-becker/the-stockroom`, also read [references/the-stockroom.md](references/the-stockroom.md).

## 1. Branch in a worktree

- `git fetch origin`, then
  `git worktree add -b <type>/<topic> ~/.worktrees/<repo>-<topic> origin/main`.
- Work only there. `/tmp` is wiped on container restart; `~/.worktrees` persists.

## 2. Change

- One concern per PR. Reference ADRs by number; do not restate them.
- Conventional commit titles: `feat(scope): ...`, `fix(scope): ...`, `chore(...)`,
  `docs(adr): ...`.
- End each commit message with `Co-authored-by: Copilot <223556219+Copilot@users.noreply.github.com>`.

## 3. Validate locally

- Run the smallest command that covers the change (one test, one linter), then widen only if needed.
- Note pre-existing failures in the PR instead of hiding them.

## 4. Push and open

- If `git`/`gh` auth fails, fix auth first (see the repo reference); do not work around it.
- `gh pr create` with a short body: what, order of steps if any, what is not done. Open as draft
  unless step 6 already holds.

## 5. Watch CI

- `gh pr checks <n> --watch`. On failure: `gh run view --job <id> --log-failed`, fix on the branch.
- Failure already on `main`: fix it in a separate small PR, merge it, then `gh pr update-branch`.
- Avoid pointless reruns (free on public repos, paid on private ones).

## 6. Merge policy (owner's rules)

- **Agent may merge its own PR** once all required checks pass: squash merge, delete branch.
  Exception: the owner said not to merge.
- **"Ready for review" (not draft) means the owner may merge as-is.** Mark ready only when CI is
  green and nothing is left for the agent. Otherwise keep it draft and say what is pending.

## 7. After merge

- Pull `main`; `git worktree remove ~/.worktrees/<repo>-<topic>` and `git branch -d <branch>`.
- Do any follow-up the repo reference names (releases, pin bumps).

## Improving this skill

This skill is the single source of truth for the flow. When you hit friction or a deviation (a
failed step, a workaround, a rule the owner states), propose a small PR that updates this skill,
or note it in the PR description. Put repo-specific findings in that repo's reference file.
