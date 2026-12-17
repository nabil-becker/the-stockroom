---
name: liz-std-workflows
description: The standard for a stack's workflows and raci (standard doc 3). Use when writing, reviewing or checking it. It says what must be present, never how it looks.
allowed-tools: Read, Grep, Glob
metadata:
  version: "1.1.0"
  tier: primitive
  uses: "liz-doc-control"
---

# Standard doc 3: Workflows and RACI (primitive)

This skill holds the rules for the stack's key processes, step by step, with who does what. It is a **primitive**: the stockroom owns it, and it is the rule: change it only by a reviewed change to this skill. How the document looks is a view's
job (`liz-view-workflows` by default). A view may change the look, never drop what this skill requires.

When you check a stack's document, use `checklist.md` (beside this file) and report each item
as met, partly met or missing, with the file and line it rests on.

## Where it lives

`docs/architecture/03-workflows.md` in the stack's repository.

**The board presents the managed docs and never replaces them.** Asked to produce this standard
document, write that file first. A board or diagram is made from it, never instead of it.

## Front matter

Every managed document starts with the front matter `liz-doc-control` defines:
`owner` (a role), `class`, `status`, `version`, `last_reviewed`, `next_review`, `review_trigger`.

## Required content

1. **Workflow list.** Every recurring process that changes the stack or its data, named.
2. **Swimlanes.** For each workflow, its steps in lanes, one lane per role; decisions shown as gates with their outcomes.
3. **Roles.** Named by role, never by a person; say when one person holds several roles.
4. **RACI per workflow.** One row per activity, one column per role; exactly one A per row.
5. **RACI summary.** One row per workflow for the whole stack, same role columns.
6. **Current or planned.** Steps not built yet marked (planned).
7. **Sources.** The files each workflow rests on.

Throughout: people are named by role, clients are never named, and no secret, key or token
appears.

## When it is reviewed

On a trigger: a change to a process step, a gate or a role. On schedule: at least yearly. The review sets
`last_reviewed` and `next_review`, even when nothing else changes (`liz-doc-control`).
