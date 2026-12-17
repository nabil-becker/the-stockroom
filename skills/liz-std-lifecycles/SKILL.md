---
name: liz-std-lifecycles
description: The standard for a stack's data and process lifecycles (standard doc 5). Use when writing, reviewing or checking it. It says what must be present, never how it looks.
allowed-tools: Read, Grep, Glob
metadata:
  version: "1.2.0"
  tier: primitive
  uses: "liz-doc-control"
---

# Standard doc 5: Data and process lifecycles (primitive)

This skill holds the rules for how each class of data, and each managed process artefact, moves from creation to disposal. It is a **primitive**: the stockroom owns it, and it is the rule: change it only by a reviewed change to this skill. How the document looks is a view's
job (`liz-view-lifecycles` by default). A view may change the look, never drop what this skill requires.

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

`docs/architecture/05-lifecycles.md` in the stack's repository.

**The board presents the managed docs and never replaces them.** Asked to produce this standard
document, write that file first. A board or diagram is made from it, never instead of it.

## Front matter

Every managed document starts with the front matter `liz-doc-control` defines:
`owner` (a role), `class`, `status`, `version`, `last_reviewed`, `next_review`, `review_trigger`.

## Required content

1. **Data classes.** Every class the stack holds, matching the classes it declares.
2. **Stages.** For each class: create, store, use, share, archive, destroy, each with where it happens and who acts.
3. **Retention.** For each class a retention period and its rule; `unknown` is allowed only as a recorded gap.
4. **Disposal.** How each class is destroyed or why it cannot be, and who gives the word.
5. **Process lifecycles.** For each kind of thing the stack runs or moves through a process
   (for example a work item, a release, an agent, a pipeline item, a managed document): its
   states, the transitions between them, what triggers each transition and who or what acts,
   what is recorded at each, and its end states. The stack's own lifecycle is not described
   here: it is kept in the stack's own state document.
6. **Managed documents.** The stack's own documents follow `liz-doc-control`.
7. **Register.** One table: class, owner, sensitivity, system of record, retention, disposal, gap.

Throughout: people are named by role, clients are never named, and no secret, key or token
appears.

## When it is reviewed

On a trigger: a change to a data class, a retention rule or a disposal step. On schedule: at least yearly. The review sets
`last_reviewed` and `next_review`, even when nothing else changes (`liz-doc-control`).
