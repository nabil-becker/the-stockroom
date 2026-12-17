---
name: liz-std-data-model
description: The standard for a stack's data model (erd) (standard doc 6). Use when writing, reviewing or checking it. It says what must be present, never how it looks.
allowed-tools: Read, Grep, Glob
metadata:
  version: "1.2.0"
  tier: primitive
  uses: "liz-doc-control"
---

# Standard doc 6: Data model (ERD) (primitive)

This skill holds the rules for the shapes of the stack's records and how they relate. It is a **primitive**: the stockroom owns it, and it is the rule: change it only by a reviewed change to this skill. How the document looks is a view's
job (`liz-view-data-model` by default). A view may change the look, never drop what this skill requires.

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

`docs/architecture/06-data-model.md` in the stack's repository.

**The board presents the managed docs and never replaces them.** Asked to produce this standard
document, write that file first. A board or diagram is made from it, never instead of it.

## Front matter

Every managed document starts with the front matter `liz-doc-control` defines:
`owner` (a role), `class`, `status`, `version`, `last_reviewed`, `next_review`, `review_trigger`.

## Required content

1. **Entities.** Every record shape the stack writes or relies on: manifests, entries, extracts, configuration records.
2. **Schema and version.** For each entity, where its schema is defined and its version; a shape defined only in code is named as such.
3. **Keys.** Each entity's identifying key.
4. **Relationships.** Each relationship with its cardinality.
5. **Stores.** Which store holds each entity, grouped as in the data flows.
6. **Current or planned.** Schemas decided but not built marked (planned).
7. **Sources.** The files that define each entity.

Throughout: people are named by role, clients are never named, and no secret, key or token
appears.

## When it is reviewed

On a trigger: a change to a schema (a version bump, a new or removed field or entity). On schedule: at least yearly. The review sets
`last_reviewed` and `next_review`, even when nothing else changes (`liz-doc-control`).
