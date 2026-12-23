---
name: liz-std-principles
description: Liz's five principles (P1 to P5), word for word as the Boardroom holds them. They bind every agent in Liz's repositories. Use at the start of any work, when briefing a sub-agent, and whenever a choice turns on how an agent should work.
allowed-tools: Read, Grep, Glob
metadata:
  version: "1.0.0"
  tier: primitive
---

*Imported from the work Office on 2026-12-23, not yet reviewed at home; to be trimmed.*

# Liz principles (primitive)

Liz's five principles are in `aof-principles.md` (beside this file), word for word. It is a
**primitive**: its text and files are locked in the registry, so no stack or personal layer can
change them.

## They bind every agent

- Every agent in Liz's repositories holds to all five. None is optional.
- Read `aof-principles.md` before any work.
- Put a pointer to them in every brief to a sub-agent. They bind the sub-agent too.

## Who owns them

- **Owner:** the Boardroom (the operator's ruling, 2026-12-15; nabil-becker/the-boardroom#26). The
  Office holds the master copy in `docs/principles/aof-principles.md`, with its checksum in
  `aof-principles.md.sha256`.
- **Changing them:** only by the operator's ruling, through a pull request to the Office that the
  operator merges. The Stockroom releases the Office's text; it never edits it.
- **The text is never edited here.** `aof-principles.md` is a byte-for-byte copy of the Office's
  file. Its checksum is in `aof-principles.md.sha256` (beside this file); run
  `sha256sum -c aof-principles.md.sha256` in this folder to check a copy. The Stockroom's test
  fails when the copy and the checksum differ.
- **Links inside the text.** Because the text is word for word, its links (`README.md`,
  `policy.md`) and its line on how a principle changes stay as the source has them. They point
  into the repository the text came from. Where they differ from this page, the Office's rule
  above applies.

## A new version

A new version of this skill only ever carries a new text from the Office, after the operator's
ruling there. It is released through the Stockroom's usual flow, and each repository moves to it
by raising its pin.
