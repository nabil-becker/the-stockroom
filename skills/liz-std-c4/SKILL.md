---
name: liz-std-c4
description: The standard for a stack's C4 models (standard doc 2). Use when writing, reviewing or checking a stack's C4 views. It says what must be present, never how it looks.
allowed-tools: Read, Grep, Glob
metadata:
  version: "1.2.0"
  tier: primitive
---

# Standard doc 2: C4 models (primitive)

This skill holds the rules for a stack's C4 document. It is a **primitive**: the stockroom owns it, and it is the rule: change it only by a reviewed change to this skill. How the document is drawn is a **view**'s job (`liz-view-c4` by default).
A view may change the look. It never drops anything this skill requires.

When you write or review C4 models, apply every rule below. When you check a stack's models, use
`checklist.md` (beside this file) and report each item as met, partly met or missing, with the
file and line it rests on.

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

- `docs/architecture/02-c4.md` in the stack's repository.

**The board presents the managed docs and never replaces them.** Asked to produce this standard
document, write that file first. A board or diagram is made from it, never instead of it.

## Front matter

Every managed document starts with these fields:

| Field | Rule |
|---|---|
| `owner` | A role (for example `stack architect`), never a person's name |
| `class` | The privacy class of what the document describes |
| `status` | `current`, `draft` or `superseded` |
| `version` | Raised on every reviewed change |
| `last_reviewed`, `next_review` | ISO dates; `next_review` is at most a year after `last_reviewed` |
| `review_trigger` | The paths whose change makes this document due for review |

## Required content

1. **Level 1, system context.**
   - The stack as one system.
   - The people who use it, by role.
   - Every external system it exchanges data with.
   - Each relationship labelled with what passes.
2. **Level 2, containers.**
   - Every separately running or deployed unit and every data store, each with its technology
     and one-line responsibility.
   - Each relationship labelled with what passes and how (protocol, mount or file).
3. **Level 3, components.** One component view per container.
4. **Current or planned.** Every element is drawn as it is in the code today. Anything decided
   but not built is marked `(planned)`.
5. **Sources.** Each view names the files it rests on (three to eight), so a reviewer can check
   it against the code.
6. **Names.**
   - People are named by role.
   - Clients are never named; say "a client room" or "a client".
   - Secrets, keys and tokens never appear.

## When it is reviewed (DM4)

- **On a trigger:** a change that adds or changes a container, a component or an interface
  between them.
- **On schedule:** at least once a year.

The review sets `last_reviewed` and `next_review`, even when nothing else changes.
