---
name: liz-std-data-flows
description: The standard for a stack's data flows (standard doc 4). Use when writing, reviewing or checking it. It says what must be present, never how it looks.
allowed-tools: Read, Grep, Glob
metadata:
  version: "1.1.0"
  tier: primitive
  uses: "liz-doc-control"
---

# Standard doc 4: Data flows (primitive)

This skill holds the rules for where the stack's data comes from, where it goes and which trust boundaries it crosses. It is a **primitive**: the stockroom owns it, and it is the rule: change it only by a reviewed change to this skill. How the document looks is a view's
job (`liz-view-data-flows` by default). A view may change the look, never drop what this skill requires.

When you check a stack's document, use `checklist.md` (beside this file) and report each item
as met, partly met or missing, with the file and line it rests on.

## Where it lives

`docs/architecture/04-data-flows.md` in the stack's repository.

**The board presents the managed docs and never replaces them.** Asked to produce this standard
document, write that file first. A board or diagram is made from it, never instead of it.

## Front matter

Every managed document starts with the front matter `liz-doc-control` defines:
`owner` (a role), `class`, `status`, `version`, `last_reviewed`, `next_review`, `review_trigger`.

## Required content

1. **Level 0.** The stack as one process with every external entity and every flow in or out, each labelled with the data item.
2. **Level 1.** The stack's numbered processes and data stores (D1, D2, ...), with every flow between them.
3. **Trust boundaries.** Every boundary a flow crosses (machine, tenant, organisation, client room), drawn and named.
4. **Storage tiers.** Each store's tier (Git, shared folder, personal folder, working set; ADR 0022).
5. **Leak paths.** Every flow that leaves the cluster or the LAN, with its guard or its gap.
6. **Restricted data.** Where PHI or client material flows, and the control on each such flow.
7. **Sources.** The files each diagram rests on.

Throughout: people are named by role, clients are never named, and no secret, key or token
appears.

## When it is reviewed

On a trigger: a change that adds a store, a flow, a leak path or a trust boundary. On schedule: at least yearly. The review sets
`last_reviewed` and `next_review`, even when nothing else changes (`liz-doc-control`).
