---
owner: Veronica
class: architecture
status: current
version: 1
last_reviewed: 2026-12-12
next_review: 2027-12-12
review_trigger: devcontainer-features/src/register-engine/registerengine/**, devcontainer-features/src/register-engine/SPEC.md
---

# register-engine: data flows

How data moves through the engine, in the form of `liz-std-data-flows` and `liz-view-data-flows`
(Mermaid, boundaries as subgraphs, a flow table after each diagram), and next to
[components.md](components.md). The engine keeps no state of its own: every store, key and file below
belongs to a capability Feature or to the reader that calls it. The lifecycles of the same data are in
[lifecycles.md](lifecycles.md).

This document describes what is implemented today. A flow that is specified (SPEC.md) or being
built, but that no code in `registerengine/` or the `register-engine` command runs yet, is marked
**planned** and drawn dashed. Planned today: the `watch` command and its feed, the `index` command,
the mirror, and every command that writes (`add`, `sync`, `roster`, `rule`,
`prune`; the library has `adapters.add` and `adapters.sync`, which a capability Feature calls).

People are named by role. No key, token or entry content appears here.

## Level 0

The engine as one process, with every external entity and every flow in or out.

```mermaid
flowchart LR
  caller["Caller: an operator, an agent,<br>or a capability Feature's command"]
  cap["Capability Feature<br>(installs types; owns stores, keys, anchors)"]
  stores["Stores: folders the caller names"]
  keys["Writer's private key"]
  writer["Local writer: an agent that cannot sign<br>(drop folder or socket)"]
  guardcmd["Adopter's guard command"]
  anchors["Reader's anchors file"]
  engine(("register-engine"))
  cap -->|"type modules (types.d)"| engine
  caller -->|"verify, types, check, version"| engine
  caller -->|"library calls: read, add, sync"| engine
  stores -->|"entries (signed packets)"| engine
  engine -->|"valid entries"| stores
  anchors -->|"operator keys the reader trusts"| engine
  keys -->|"private key path (signing)"| engine
  engine -->|"entry body, to be signed"| guardcmd
  guardcmd -->|"exit status, first line of stderr"| engine
  engine -->|"report: counts, refusals, flags"| caller
  engine -.->|"planned: change feed lines, index file"| caller
  writer -->|"entry body: drop file or socket request"| engine
  engine -->|"socket reply: id or refusal"| writer
```

| # | From | To | Data item | Boundary crossed | Guard |
|---|---|---|---|---|---|
| L0-1 | Capability Feature | Engine | Type module (`types.d/<feature>.py`) | B2 | Root-owned folder, no symlink, isolated interpreter (`registertypes.load`) |
| L0-2 | Caller | Engine | Command line: store folder, register name, type, anchors file | B1 | Arguments checked (`cli.py`) |
| L0-3 | Store | Engine | Entry bytes | B1 | Every entry checked on every read (SPEC.md, "Checking an entry") |
| L0-4 | Anchors file | Engine | Operator public keys with their principal and any `until=` | B4 | Never read from a store (`adapters.load_anchors`) |
| L0-5 | Engine | Store | Valid entry, put once | B1 | Only checked entries are put; never replaces one (`Store.put`) |
| L0-6 | Engine | Writer's key | Body bytes to sign; signature returned | B3 | `ssh-keygen -Y sign` through sign-packet; the key stays in the caller's file; the engine passes its path |
| L0-7 | Engine | Guard command | Exact body bytes on stdin | B5 | Fixed environment (`guard_env`), time limit, no token or agent |
| L0-8 | Guard command | Engine | Exit status; first line of stderr | B5 | Anything but exit 0 refuses (`guarded`); the entry is not repeated |
| L0-9 | Engine | Caller | Report: counts, refusal codes and ids, flags | none | Never carries entry content |
| L0-10 | Engine | Caller | Change feed lines, SQLite index | B1 | **Planned.** Library only today (`adapters.since`, `feed_line`, `write_sqlite`) |
| L0-11 | Local writer | Engine | Entry body `{kind, data}`: a file in the drop folder, or one `add` request on the Unix socket (`ingest socket`, route `socket`) | B1 | Same check-and-sign path for both (`_sign_body`); the socket is mode 0600 and the peer's user id must be the engine's (`SO_PEERCRED`); the entry is signed with the route's key and `data.route` is set |
| L0-12 | Engine | Local writer | Socket reply: the entry id, or the refusal code and reason. Engine down: no reply, the writer falls back to the drop folder | B1 | Never carries entry content |

## Level 1

The engine's processes (P) and data stores (D).

```mermaid
flowchart LR
  subgraph caller_side["Caller and capability Feature"]
    cli["Caller"]
    D4[("D4 types folder")]
    D2[("D2 anchors file")]
    D3[("D3 checked-signature record")]
    key["Writer's private key"]
  end
  subgraph store_side["Store (untrusted)"]
    D1[("D1 live store: one entry file per id")]
    D6[("D6 mirror")]
  end
  subgraph engine["register-engine process"]
    P1["P1 load types"]
    P2["P2 read and check a register"]
    P3["P3 add an entry"]
    P4["P4 sync stores"]
    P5["P5 verify and report"]
    P6["P6 index"]
    P7["P7 change feed"]
  end
  subgraph subproc["Subprocesses"]
    sign["ssh-keygen: sign, verify"]
    guard["Guard command"]
  end
  D4 -->|"type modules"| P1
  P1 -->|"kinds, project"| P2
  D1 -->|"entry bytes"| P2
  D2 -->|"anchors"| P2
  D3 -->|"hashes of good signatures"| P2
  P2 -->|"hashes of new good signatures"| D3
  P2 <-->|"entry, signature"| sign
  P2 -->|"ledger: valid, held, refused, forks, flags"| P5
  P1 -->|"project: flags"| P5
  cli -->|"verify command"| P5
  P5 -->|"report"| cli
  key -->|"private key"| P3
  P3 -->|"body"| guard
  guard -->|"exit status"| P3
  P3 -->|"body to sign"| sign
  P3 -->|"read heads, check the new entry"| P2
  P3 -->|"new entry"| D1
  D1 -->|"entries"| P4
  P4 -->|"valid entries the sink lacks"| D1
  P4 -.->|"planned: both ways"| D6
  P2 -.->|"planned: ledger"| P6
  P6 -.->|"planned: index file"| cli
  P2 -.->|"planned: ledger and cursor"| P7
  P7 -.->|"planned: feed lines"| cli
```

| # | Process or store | What it does | Where in the code |
|---|---|---|---|
| P1 | Load types | Reads each module of the types folder; refuses the folder when it is unsafe | `registertypes.load` |
| P2 | Read and check a register | Checks each entry, joins sources, finds forks, rulings and prunes | `core.read` |
| P3 | Add an entry | Reads, guards, signs, checks the new entry against the store, puts it | `adapters.add` (library; no engine command) |
| P4 | Sync stores | Checks sources plus the sink, puts valid entries the sink lacks, parents first | `adapters.sync` (library; no engine command) |
| P5 | Verify and report | Reads one store as one register and reports; exit 1 on a refusal, a held entry or an unruled fork | `cli.cmd_verify` |
| P6 | Index | Rebuilds a SQLite file from a ledger, beside then moved over | `adapters.write_sqlite` (library). **Planned:** the `index` command |
| P7 | Change feed | Entries new since a cursor, as JSON lines | `adapters.since`, `feed_line` (library). **Planned:** `watch` |
| D1 | Live store | `<id>.entry` files; a put never replaces | `adapters.DirStore`, `MemoryStore` |
| D2 | Anchors file | One anchor per line, the reader's own | `adapters.load_anchors` |
| D3 | Checked-signature record | One hash per line; saves checking a signature twice. Library callers pass it to `read`, `sync` and `add`; `verify` passes none | `adapters.CheckedFile` |
| D4 | Types folder | `/usr/local/lib/register-engine/types.d/` | `registertypes.TYPES_DIR` |
| D6 | Mirror | A second store kept level with D1 by syncing each way. **Planned** (SPEC.md, "Sources, sinks and stores") | none |

The index (D5, a SQLite file) is rebuilt from D1 whenever wanted and is never a source of truth;
it is not drawn as a store because it has no flow into P2.

## Trust boundaries

| # | Boundary | What lies on each side | What crosses it, and how it is held |
|---|---|---|---|
| B1 | Store | The engine / a folder anyone with write access can change: a volume, a folder in git, a shared or network folder | Entries. A store is never trusted: every reader checks every entry it reads (SPEC.md, "Sources, sinks and stores") |
| B2 | Types folder | The engine's process / the capability Features' type modules | Python code. A module runs with the engine's own authority, so the folder and every folder above it must be root's and not writable by others; the process runs isolated (`python3 -I`) |
| B3 | Signing | The engine / `ssh-keygen` and the writer's private key file | A body to sign and a signature. The engine passes the key's path and reads only its public half; the private half is used by `ssh-keygen` |
| B4 | Reader's configuration | The engine / the anchors file and the checked-signature record | Operator public keys; hashes. Neither is read from a store |
| B5 | Guard | The engine / an adopter's own command | Body bytes in; an exit status and one line out. Fixed environment, time limit |
| B6 | Machine and network | A caller's machine / another machine sharing a store (shared folder, git remote) | Entries only. The engine itself opens no network connection and downloads nothing; moving a store between machines is the capability Feature's or git's |

Tenant, organisation and client-room boundaries are not drawn: the engine has no notion of them. A
register's roster says which keys may write it, and each register has its own roster.

## Storage tiers

Tiers are the four of ADR 0045 of AOF (1 git, 2 shared folder, 3 personal folder, 4 working set).
The engine keeps no store, so each tier is the caller's choice; the table says what each kind of
data is placed at.

| Store | Tier | Chosen by | Note |
|---|---|---|---|
| D1 live store | 1, 2 or 3 | The capability Feature | A type with `outside_git` set must not be in a git repository; the engine reports the flag (`register-engine types`) and does not enforce it |
| D6 mirror (planned) | 1 | The capability Feature | A copy for where the live store cannot be, such as a git working tree |
| D2 anchors file | 3 | The reader | Never in a store the reader does not control |
| D3 checked-signature record | 3 or 4 | The reader | Rebuildable: losing it costs only re-checking |
| D4 types folder | none (image) | The capability Feature's install | Rebuilt with the image |
| Index (planned command) | 4 | The caller | Rebuildable from D1 |

## Leak paths

The engine opens no network connection. What leaves the process or the machine:

| Flow | Leaves | Guard | Gap |
|---|---|---|---|
| L0-5 Valid entries put into a sink | To whatever the sink is: a shared folder, a git working tree | The sink is the caller's choice; an optional guard checks each entry before it is put (`sync`) | Entries are stored in the clear and are never deleted by the engine, so what is written is copied wherever the register is. A type must not carry a secret in `data` |
| L0-7 Body to the guard command | To an adopter's own command | Fixed environment: a `PATH`, the locale and the register name; no token, SSH agent or `BASH_ENV` | The command is the adopter's and runs as the writer |
| L0-9 Report to the caller | Standard output | Carries ids, counts, codes and flags, never entry content; a guard refusal names the exit and one line of the guard's stderr, never the entry | A flag a type raises is that type's text |
| L0-10 Feed lines (planned) | A pipe to a bridge to another protocol | Every line printed has passed every check | The line carries the entry's `data` in full |
| Pruned line | Never copied on | A counted prune keeps `sync` from putting a ruled-out line into a store that lacks it | Anything copied before the prune stays where it went |

## Restricted data

The engine has no notion of PHI or client material and reads `data` only through a type's checks.
It carries no restricted data of its own. Where a capability Feature puts such data in a register,
that Feature's data-flow document names it and its control. The engine's controls on any register
are the two above: the writer's guard, and the prune of a line that must not be copied on (SPEC.md,
"Pruning"). Neither is encryption: an entry is readable by anyone who reads the store.

## Sources

| Diagram | Rests on |
|---|---|
| Level 0, Level 1 | `registerengine/cli.py`, `registerengine/core.py` (`read`), `registerengine/adapters.py` (`add`, `sync`, `write_sqlite`, `since`, `feed_line`, `Guard`, `guard_env`, `load_anchors`, `CheckedFile`, `DirStore`), `registerengine/registertypes.py` (`load`, `TYPES_DIR`) |
| Ingest routes | `registerengine/cli.py` (`cmd_ingest_drop`, `cmd_ingest_socket`, `_sign_body`), `SPEC.md` ("Ingest routes") |
| Planned flows | `SPEC.md` ("Sources, sinks and stores", "A writer's guard", "The change feed") |
| Trust boundaries | `registerengine/registertypes.py` (module docstring), `NOTES.md` ("Types"), `SPEC.md` ("Anchors", "Register types") |
