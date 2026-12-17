---
name: liz-std-state
description: The standard for a stack's state of the stack (standard doc 1). Use when writing, reviewing or checking it. It says what must be present, never how it looks.
allowed-tools: Read, Grep, Glob
metadata:
  version: "1.2.0"
  tier: primitive
  uses: "liz-doc-control"
---

# Standard doc 1: State of the Stack (primitive)

This skill holds the rules for the stack's one-page account of itself: what it is, who owns it, where it stands against its targets and what it is doing about the gaps. It is a **primitive**: the stockroom owns it, and it is the rule: change it only by a reviewed change to this skill. How the document looks is a view's
job (`liz-view-state` by default). A view may change the look, never drop what this skill requires.

When you check a stack's document, use `checklist.md` (beside this file) and report each item
as met, partly met or missing, with the file and line it rests on.

## Stack, target state and changes

The same in all seven `liz-std-*` skills.

- **Stack:** a set of parts that one owner runs or releases together and documents as one. It does
  not have to be deployed: a skill ecosystem (a set of skills and the tools that deliver them) is a
  stack. When a required item has no counterpart in the stack, keep its heading and say "none" and why.
- **Target-state document:** this same document, at the same path, with the decided changes marked
  in it. It is never a second file. It shows what exists today plus what is decided, not ideas still
  under discussion. If nothing is built yet, everything is marked and `status` is `draft`.
- **Marking a change from today:** write `(planned)` after the name of anything decided but not
  built. For something that exists and will change or go, keep it as it is today and add what will
  happen: `(planned: removed)`, `(planned: moves to the cluster)`. Use no other tag, label or colour
  for this. Remove the mark in the change that builds it.

## Where it lives

`docs/architecture/01-state-of-the-stack.md` in the stack's repository.

**The board presents the managed docs and never replaces them.** Asked to produce this standard
document, write that file first. A board or diagram is made from it, never instead of it.

## Front matter

Every managed document starts with the front matter `liz-doc-control` defines:
`owner` (a role), `class`, `status`, `version`, `last_reviewed`, `next_review`, `review_trigger`.

## Required content

1. **Purpose and scope.** What the stack is for, what it is not for, and its umbrella.
2. **Ownership.** Owner, steward and custodian, each by role.
3. **The pinned standards release.** The release tag or commit of this stockroom the stack follows.
4. **Levels.** Per area the stack tracks (for example security, backup, observability): target, current level and the date it was last checked.
5. **Technology conformance.** Every discouraged or unacceptable technology in use, each with a waiver id or a roadmap line.
6. **Waivers.** Every open waiver with its expiry date.
7. **Top risks.** At most five, each with what would reduce it.
8. **Roadmap.** A link to the roadmap and the next step on it.
9. **Links.** The other six standard documents of the stack.

Throughout: people are named by role, clients are never named, and no secret, key or token
appears.

## When it is reviewed

On a trigger: each quarterly maturity cycle (or the stack's own cycle), and after every check against the targets. On schedule: at least every quarter. The review sets
`last_reviewed` and `next_review`, even when nothing else changes (`liz-doc-control`).
