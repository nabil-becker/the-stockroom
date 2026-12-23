# The Practice's entities and their fields

Content only: each stack or umbrella keeps these however it likes, and maps its own names to
these. "Role" fields never hold a person's name. Optional fields are marked *(opt)*.

## Umbrella

| Field | Content |
|---|---|
| `id` | Stable, lowercase (for example `platform`) |
| `name` | Display name |
| `owner` | Role that answers for the umbrella's assessment |
| `stacks` | Its member stacks, one or more |
| `release` | The pinned Practice release: tag and sha256 |

## Stack

| Field | Content |
|---|---|
| `id` | Stable, lowercase (for example `liz-workshop`) |
| `umbrella` | Exactly one umbrella id |
| `repository` | Where its code and standard docs live: a repository, or a dedicated folder of one |
| `owner`, `architect` | Roles |
| `classes` | The privacy classes it holds |
| `status` | Its own lifecycle: `proposed`, `onboarding`, `active`, `deprecated` or `retired`; the hub keeps it (SD-3) |

## Pillar

| Field | Content |
|---|---|
| `id` | For example `GOV`, `STO`, `SEC` |
| `name` | Display name |
| `status` | `drafted` or `scope only` |

## Requirement

| Field | Content |
|---|---|
| `id` | `<pillar>-<level>.<n>`, for example `GOV-2.5`; never reused |
| `pillar`, `level` | Its pillar and level (1 to 5) |
| `keyword` | `MUST`, `SHOULD` or `MAY` |
| `text` | The requirement, naming no tool |
| `evidence` | What shows it is met, as a capability, not a tool |
| `check` | The check that proves it, or `gap` with why |
| `friction` *(opt)* | Ids of the friction reports behind it |
| `since` | The Practice release that introduced or last changed it |

## Target

| Field | Content |
|---|---|
| `umbrella`, `pillar`, `level` | What is aimed for |
| `set_on`, `set_by` | Date and role |
| `due` | The cycle it is due by |
| `reason` | Why this level |

## Verified level

| Field | Content |
|---|---|
| `umbrella`, `pillar`, `level` | What the hub verified |
| `date` | The Verify date |
| `release` | The Practice release the umbrella was pinned to |
| `note` | Where the Verify note is |

## Waiver

| Field | Content |
|---|---|
| `id` | Stable, never reused |
| `umbrella`, `requirement` | What it exempts |
| `reason`, `compensating_control` | Why, and what stands in |
| `granted_on`, `expires_on` | At most 90 days apart; hard blocks (PHI, secrets) are never waived |
| `granted_by` | Role |
| `status` | `active`, `expired` or `withdrawn` |

## Friction report

| Field | Content |
|---|---|
| `target` | A requirement id, or a Practice skill and its version |
| `kind` | `unclear`, `too-costly`, `missing`, `wrong`, `no-check` or `tooling-gap` |
| `cost` | Time lost, or `blocked` |
| `what` | One or two sentences, and any workaround |
| `suggestion` *(opt)* | What would fix it |
| `lane` *(opt)* | Suggested `fast` or `slow`; the hub decides |
| `stack`, `role`, `date` | Where from, the reporter's role, ISO date |

## Decision record

| Field | Content |
|---|---|
| `id` | `ADR-NNNN` (a stack's or umbrella's) or `KDR-NNNN` (Liz's); never reused |
| `title` | The decision, as a sentence |
| `status` | `proposed`, `accepted` or `superseded` |
| `date` | ISO date of the status |
| `decided_by` | Role |
| `scope` | `stack`, `umbrella` or `liz` |
| `supersedes`, `superseded_by` *(opt)* | Decision record ids |
| `requirements` *(opt)* | Requirement ids it touches |

## Release

| Field | Content |
|---|---|
| `kind` | `practice` (a maturity model release) or `item` (a Stockroom item) |
| `item` | For an item release, `<kind>/<name>` |
| `version` | Semantic version |
| `digest` | Checksum or digest of what was released |
| `date` | ISO date |
| `word_by` | Role of the person who gave the release word |
| `lane` | `fast` (nothing a stack met can now fail) or `slow` (PI-3) |

## Managed document

| Field | Content |
|---|---|
| `path` | Where it lives in its stack's repository |
| `owner`, `class`, `status`, `version` | As DM3 sets them (`liz-doc-control`) |
| `last_reviewed`, `next_review`, `review_trigger` | As DM3 and DM4 set them |
| `kind` | `policy`, `standard`, `principles` or `template`, which set the activities it must map (see Activity); any other kind of document maps none required |
| `workflows` | Its activity mapping: for each activity its kind requires, one or more workflow ids; it may map others too (KDR-0006) |
| `measures` *(opt)* | Ids of its own measures, beyond the standard set every document has |

## Practice skill

| Field | Content |
|---|---|
| `name` | `liz-std-<topic>` (primitive) or `liz-view-<topic>` (view) |
| `kind` | `primitive` (rules, locked) or `view` (presentation, replaceable) |
| `version` | Semantic version |
| `governs` | The standard doc or requirements it covers |

## Data class

| Field | Content |
|---|---|
| `id` | Stable, lowercase (for example `audit-evidence`) |
| `name` | Display name |
| `default_retention` | Liz's default for this class (KDR-0003) |
| `retention` | The stack's own, at or below the default; never open or unknown |
| `shortened_by` *(opt)* | Privacy classes that shorten it, and to what |
| `disposal` | How a record past its retention is removed, or the recorded reason it is held |
| `workflows` | Its activity mapping: `purge` only, to one or more workflow ids that carry out its disposal (KDR-0006) |

## Workflow

A recurring process, kept as a record (KDR-0006). `liz-std-workflows` sets what a stack's
workflows must show.

| Field | Content |
|---|---|
| `id` | Stable, never reused (for example `WF-RELEASE`) |
| `name` | Display name |
| `status` | `current` or `planned` |
| `roles` | The roles it involves, never a person's name |
| `steps` | Its steps in lanes, one lane per role; each step names its lane and what it does, is marked planned when it does not exist yet, and a decision is a gate with its outcomes |
| `raci` | One row per task of the workflow, one column per role; exactly one A per row |
| `sources` | The files and decisions it rests on |

## Activity

A closed list of twelve change-management activities (KDR-0006). The list changes only by a
decision record.

| Activity | What it does |
|---|---|
| `create` | Brings a new document into force |
| `update_fast` | Changes a document in the fast lane: nothing a stack met can now fail |
| `update_slow` | Changes a document in the slow lane, through a KDR |
| `retire` | Supersedes a document; it is never deleted |
| `purge` | Removes records past their retention, or holds them on a recorded reason |
| `release` | Publishes a version through the Stockroom |
| `enforce` | Runs the checks that prove the rules hold |
| `attest` | Records that a rule with no check is met |
| `exception` | Grants, renews or withdraws a waiver |
| `review` | Reviews the document on its trigger or schedule (DM4) |
| `measure` | Collects how the document performs, by script, every time |
| `improve` | Acts on the measures through the fast or slow lane |

What each kind must map:

| Kind | Required activities |
|---|---|
| Policy | All but `purge` |
| Standard | All but `purge` |
| Principles | `update_slow`, `release`, `attest`, `review`, `measure`, `improve` |
| Template | `create`, `update_fast`, `update_slow`, `retire`, `release`, `review`, `measure`, `improve` |
| Data class | `purge` |

## Measure

One number about how a document performs (KDR-0006). The `measure` activity collects it; the
`improve` activity acts on it.

| Field | Content |
|---|---|
| `id` | Stable, never reused |
| `name` | Display name |
| `what` | What it counts or scores |
| `source` | Where the number comes from |
| `unit` | Its unit |
| `direction` | Which way is better: `lower` or `higher` |
| `threshold` | The value that calls for action, or none yet |

The standard set applies to every managed document:

- friction reports against its rules;
- waivers active and expiring;
- attestation results;
- readability score;
- reader panel pass rate;
- reviews overdue;
- time from proposal to ratification.
