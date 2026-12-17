---
name: liz-std-network
description: The standard for a stack's network and infrastructure (standard doc 7). Use when writing, reviewing or checking it. It says what must be present, never how it looks.
allowed-tools: Read, Grep, Glob
metadata:
  version: "1.2.0"
  tier: primitive
  uses: "liz-doc-control"
---

# Standard doc 7: Network and infrastructure (primitive)

This skill holds the rules for where the stack runs, how its zones connect and what is exposed. It is a **primitive**: the stockroom owns it, and it is the rule: change it only by a reviewed change to this skill. How the document looks is a view's
job (`liz-view-network` by default). A view may change the look, never drop what this skill requires.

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

`docs/architecture/07-network.md` in the stack's repository.

**The board presents the managed docs and never replaces them.** Asked to produce this standard
document, write that file first. A board or diagram is made from it, never instead of it.

## Front matter

Every managed document starts with the front matter `liz-doc-control` defines:
`owner` (a role), `class`, `status`, `version`, `last_reviewed`, `next_review`, `review_trigger`.

## Required content

1. **Zones.** Every network and hosting zone the stack uses (machine, container engine, cluster, namespace, VLAN), nested as they are.
2. **Nodes.** Every host, container, service and store, each in its zone.
3. **Links.** Each connection with its protocol and port, or its mount.
4. **Exposure.** For each node, what it accepts from outside its zone (ports, ingress, public endpoints); state plainly when nothing is.
5. **Identity.** For each node, the identity it runs as and the identities that reach it.
6. **Deployed or designed.** Anything designed in IaC with no evidence it is deployed is marked (planned).
7. **Sources.** The IaC and configuration files each view rests on.

Throughout: people are named by role, clients are never named, and no secret, key or token
appears.

## When it is reviewed

On a trigger: a change to IaC or configuration that touches network, ingress, exposure or identity. On schedule: at least every six months. The review sets
`last_reviewed` and `next_review`, even when nothing else changes (`liz-doc-control`).
