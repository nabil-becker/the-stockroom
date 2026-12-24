---
name: liz-std-metamodel
description: "The Liz Practice's metamodel (KDR-0001, the Liz architecture model): the things the Practice is made of, the fields each must carry and how they relate. Use when creating, reading, checking or exchanging any Practice record. It defines content, never formats or tools."
allowed-tools: Read, Grep, Glob
metadata:
  version: "1.0.1"
  tier: primitive
---

*Imported from the work Office on 2026-12-23, not yet reviewed at home; to be trimmed.*

# The Liz Practice metamodel (primitive)

This skill holds the Liz Architecture Practice's metamodel: its entities, the fields each must
carry, and how they relate. It is KDR-0001, "the Liz architecture model", carried to every agent,
as amended by KDR-0006 (workflows, change-management activities and measures).
It is a **primitive**: its text and files are locked in the registry.

## Content, not form

The metamodel says **what** a record must contain. It never says how a record is stored, which
tool writes it, or which file format it uses. Each stack and umbrella maps its own records to
these fields; renaming a field is fine, losing one is not.

The fields are binding wherever a record **crosses an umbrella**: when the hub reads it, or when
another umbrella relies on it (ER-1). Inside one umbrella, its own records may carry more.

## The entities

See `entities.md` (beside this file) for every entity's fields.

| Entity | What it is |
|---|---|
| Umbrella | The unit the Practice grades: one owner, one assessment (MM8) |
| Stack | A repository, or a dedicated folder of one, and what runs from it; belongs to exactly one umbrella; its `status` is its own lifecycle |
| Pillar | One part of the Practice with its own maturity model |
| Requirement | One rule of a pillar, at one level |
| Target | The level an umbrella aims for in one pillar |
| Verified level | The level the hub verified for an umbrella in one pillar |
| Waiver | A dated, time-boxed exception to one requirement for one umbrella |
| Friction report | One instance of a Practice rule getting in the way (PI-1, PI-2) |
| Decision record | An ADR (a stack's or umbrella's) or a KDR (Liz's) |
| Release | A Practice model release, or a Stockroom item's release |
| Managed document | A document a stack keeps on purpose (DM2, DM3); maps each activity its kind requires to workflows (KDR-0006) |
| Practice skill | A Stockroom skill: a primitive (rules, locked) or a view (presentation) |
| Data class | What kind of record something is (for example audit evidence or logs), with its retention; a second axis beside the privacy class; maps `purge` to workflows (KDR-0006) |
| Workflow | A recurring process, kept as a record: its steps in lanes by role, its gates and its RACI (KDR-0006, `liz-std-workflows`) |
| Activity | One of twelve change-management activities, a closed list (KDR-0006) |
| Measure | One number about how a document performs, collected by script every time, with a threshold that calls for action (KDR-0006) |

## How they relate

```
Umbrella 1 ── 1..n Stack 1 ── 0..n Managed document
Umbrella 1 ── 0..n Target n ── 1 Pillar 1 ── 1..n Requirement
Umbrella 1 ── 0..n Verified level n ── 1 Pillar
Umbrella 1 ── 0..n Waiver n ── 1 Requirement
Stack 1 ── 0..n Friction report n ── 1 Requirement or Practice skill (its target)
Decision record 0..n ── 0..n Requirement (the requirements it touches)
Decision record 0..1 ── supersedes ── 0..1 Decision record
Release 1 ── 1..n Requirement (a model release) or 1 Practice skill (an item release)
Practice skill (view) n ── 1 Practice skill (the primitive it presents)
Stack 1 ── 1..n Data class (the kinds of record it keeps, each with its retention)
Stack 1 ── 0..n Workflow
Managed document n ── n Workflow, per Activity (each activity its kind requires: one or more workflows)
Data class n ── 1..n Workflow, for Activity purge (purge carries out its disposal)
Workflow n ── 0..n Activity (the change-management activities it carries out)
Managed document n ── n Measure (the standard set, and its own)
```

One workflow may serve many documents, and one document many workflows.

## Rules

- **Identities never change.** Requirement, decision record and waiver ids are not renumbered or
  reused; a replacement supersedes.
- **People by role.** Every "by" field names a role, never a person.
- **No restricted content.** No record carries client names, secrets or PHI.
- **Cardinality.** An umbrella holds one or more stacks; a stack belongs to exactly one umbrella.
- **Every document maps its activities.** A managed document maps each activity its kind requires
  to one or more workflows (KDR-0006). `entities.md` lists the twelve activities and what each
  kind requires.
- **Purge is for records.** A data class maps `purge`, which carries out its disposal. A document
  is superseded (`retire`), never purged.
- **Measures close the loop.** Every managed document is measured by the standard set, and may
  add its own. A target whose friction does not fall after a release is reopened (PI-6).
