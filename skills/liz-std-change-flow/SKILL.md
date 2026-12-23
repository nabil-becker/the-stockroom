---
name: liz-std-change-flow
description: Liz's change-flow policy (POL-CHANGE-FLOW) as what every repository's CONTRIBUTING.md must state about how a change moves, from an issue to a merged change. Use when writing, reviewing or checking a CONTRIBUTING.md, or when working out how a change moves in a Liz repository. It says what must be stated, never the words.
allowed-tools: Read, Grep, Glob
metadata:
  version: "1.0.0"
  tier: primitive
---

*Imported from the work Office on 2026-12-23, not yet reviewed at home; to be trimmed.*

# Liz change flow (primitive)

This skill holds what a Liz repository's `CONTRIBUTING.md` must state about how a change moves.
It is a **primitive**: its text and files are locked in the registry, so no stack or personal
layer can change them. The words of a `CONTRIBUTING.md` are a **view**'s job
(`liz-view-change-flow` by default). A repository may replace the view with its own guide. Its
guide never drops anything this skill requires.

**Source:** nabil-becker/the-boardroom `policies/POL-CHANGE-FLOW`, version 1.2.0 (rules CHG-FLOW-1
to CHG-FLOW-15). The Office owns the policy; this skill carries it and never changes a rule. Each
item below cites the rule it comes from. Where this page and the policy differ, the policy wins.

When you write or review a `CONTRIBUTING.md`, apply every item below. When you check one, use
`checklist.md` (beside this file) and report each line as met, partly met or missing, with the
file and line it rests on.

## Words

- A **work item** is an issue, a sub-issue or a change.
- An **initiative** is a parent issue for one thread of work. Its sub-issues, in any Liz
  repository, are that thread's work.
- A **change** carries one unit of work into the main branch: a pull request, or a commit in a
  lane.
- A **lane** decides who merges (PI-3). The **slow lane** holds a new or tighter rule; the
  operator's merge ratifies it. The **fast lane** holds wording only: nothing that met the old
  version can fail the new one.
- **Deployed state** is any path whose merge changes what runs.
- The **hand-off** ends a unit of work: Outcome, Outputs, Evidence, Friction, For the
  repository, Decisions needed.
- The **operator** is the person who decides. A role, never a name.

## What the repository keeps

1. **Root files (CHG-FLOW-1).** The repository MUST keep at its root `CONTRIBUTING.md`,
   `Taskfile.yml`, `registry.yml` and `AGENTS.md`. `AGENTS.md` is the one agent-instruction file;
   any other agent file (for example `CLAUDE.md`) only points to it.

## What CONTRIBUTING.md must state

2. **Issues (CHG-FLOW-2).** Work is tracked as issues in the repository. It says where an issue's
   type is read (a label or one of the org's Issue Types: the repository chooses), and that open
   issues show in the org-wide issue views.
3. **Who does what (CHG-FLOW-3).** Who opens, who moves and who closes each work item: the issue,
   the sub-issue and the change. And how another repository can promote one of its issues to an
   initiative or take it over. Where the guide says nothing, the Office does not move the issue: it
   opens its own issue with a **Source** line that links the original, comments on the original
   with a link back, and then closes the original or leaves it open by this repository's rules.
4. **Stages (CHG-FLOW-4).** The stage of a work item is read from the issue's Status field, never
   from a label. It names the stages and who sets each one.
5. **Initiatives (CHG-FLOW-5).** Each thread of work has an initiative: a parent issue whose
   sub-issues, in any Liz repository, are its work.
6. **Blocked (CHG-FLOW-6).** A work item that waits on another is marked as blocked by it on the
   issue (the blocked-by link), not only in its text.
7. **Waiting on the operator (CHG-FLOW-7).** A work item waiting on the operator shows it by
   Status: its issue or sub-issue is In review. A pull request that needs the operator's merge is
   found through its sub-issue's Status, not by a review request. The view of open pull requests
   is `org:nabil-becker is:pr is:open author:@me`.
8. **One unit, one change; undo (CHG-FLOW-8).** How one unit of work maps to a branch and to one
   change, and that a change is undone by a new change that reverts it.
9. **Who merges (CHG-FLOW-9).** Who may merge, and which changes wait for a person's merge: at
   least changes to deployed state and slow-lane changes to a rule.
10. **Checks (CHG-FLOW-10).** The checks a change passes before it merges, by name, and that none
    is bypassed without the operator's recorded ruling.
11. **Checks never lapse (CHG-FLOW-11).** A stricter old check is not removed or weakened before
    its replacement exists and runs.
12. **The operator's actions (CHG-FLOW-12).** The actions that never follow from a merge and need
    the operator's ruling, as a list: for example a deploy, a release, making anything public.
13. **The record (CHG-FLOW-13).** Each unit of work leaves one entry in an append-only ledger,
    with its friction and resources, and ends with the hand-off.
14. **What never goes in (CHG-FLOW-14).** Secrets, PHI, a person's email address and any word on
    the repository's redact list never go into the repository.
15. **Changing the flow (CHG-FLOW-15).** How to propose a change to the flow itself: in the
    repository's own issues, or in the Office for what the policy requires.

Items 1, 5, 6, 7 and 11 bind what the repository does, not only what its guide says. The guide
states them so every contributor follows them; the Office's audit checks the practice.

## What it does not govern

- The commit check and CI: each repository keeps its own. Only that they are named and never
  bypassed (item 10).
- `.devcontainer/`: the Office's environment policy covers it.
- Wording, order and layout: a guide may use any words, and may add rules of its own, as long as
  every item above is stated and nothing contradicts it.

## When a rule cannot be met

A repository that cannot meet a rule asks the Office for a waiver. A waiver is dated, and it
ends. The guide says so where the waiver applies.

## A new version

A new version of this skill only carries a new version of POL-CHANGE-FLOW from the Office, after
the operator's ruling there. The Office's lane carries over: a tighter rule is a slow-lane
release here too.
