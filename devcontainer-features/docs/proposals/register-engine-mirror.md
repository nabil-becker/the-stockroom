# Plan: the register mirror

Status: decided 2026-12-12 (stockroom issue #79, under the spigot story #75): not built in register-engine now. It is a plan, so the decision is recorded and the work can start from here. Nothing in it is in force until built.

## What exists

- [SPEC.md](../../src/register-engine/SPEC.md), "Sources, sinks and stores", defines a **mirror**: a second store kept level with a register's live store by syncing each way (the mirror into the live store, then the live store into the mirror). It is for somewhere the live store cannot be, such as a git working tree.
- The library has the one primitive it needs: `adapters.sync`, including `read_sink=False` for a mirror filled from its live store, and the guard, prune and ruled-out rules a mirror must obey.
- No command and no function named `mirror` exists. `NOTES.md` lists `mirror` among the commands a capability Feature gives, not the engine.

## Decision

Do not build a `mirror` command in the engine. The engine's commands read (`verify`, `watch`, `index`), and the one that writes (`ingest drop`, #80) writes only to a store it is given, with its own key. A mirror's timing belongs to the writer that knows the moment the copy is taken (for git, before the records are committed). A command in the engine would have to guess that moment, the live store's writer lock, and which guard to run. Those belong to the capability Feature that owns the register.

## Plan

1. The first capability Feature that stores a register in git (the spigot's log type, #75) gives a `mirror` command: two `adapters.sync` calls, the mirror into the live store, then the live store into the mirror (`read_sink=False`), under the register's guard, run by the one writer at the commit moment.
2. It refuses a mirror that is the live store, and gives a register of an `outside_git` type none.
3. The bucket sync-and-prune tool (rclone) is a second store of the same kind; it reuses the same two calls and decides its own moment.
4. If a second Feature needs the same command, move it into the engine then, with the writer's moment passed in by the caller.

Tests belong with the Feature: a mirror fills from the live store, takes a merge made on another branch at the next sync, never copies a pruned line, and is refused when it is the live store.

## Out of scope

The bucket sync-and-prune tool itself, and the spigot's ingest routes (#80).
