# OpenCode harnesses and memory: the stack, the record, the pipeline, the plane

Status: **accepted 2026-12-29 (the Operator; every question answered the same day, `r`).** Not built.
The architecture review ran (below); the design sections carry its fixes. The six standing
documents are NOT edited in the landing PR: per `docs/architecture/README.md` they change in the
pull requests that build the slices; the deltas they will carry are named in the Deltas section.
Working name: harness-stack (file `opencode-harness-stack.md`). Three companion boards exist
(target state, the WebUI session ruling, the draft location); they are presentation, not the record.

## What exists

- Four OpenCode surfaces: the CLI (terminals, devcontainers), OpenCode Desktop (workstation), OpenCode
  Android (thin client of `opencode serve`), and Open WebUI (family and operator chat, SSO-gated).
  The Android client runs no inference and holds no model configuration; it inherits the server's.
- `opencode serve` (OpenCode 2 shared service): the CLI, Desktop and Android all attach to one service
  per machine; sessions and `opencode.db` are the server's, not the clients'.
- Coder workspaces as the estate's session orchestrator: the restricted "lockbox" (the locked
  template, #689) runs as Kata VMs in the homelab k8s, scheduled to the laptop pool else bob — never
  on a workstation. It spawns child devcontainer containers for the real work; one service per machine;
  devcontainers keep their own shared service. The `opencode-serve` workspace parameter (the #679
  pattern) starts the service at post-start, so a phone reconnect finds it behind nothing but Tailscale
  and its password. The lockbox is egress-locked: the gateway and a short allow-list answer;
  `api.fireworks.ai` and OpenBao do not.
- The register (register-engine, vendored; facilitator and its successor peitho write to it): signed
  `conversation` entries are the record of what people and models said, plus `work`, `run` and `roster`
  kinds; names are guarded by kind.
- Loki on the homelab cluster (monitoring namespace, MinIO + R2 `workshop-loki-logs`), dashboards in
  Grafana; OpenBao audit already flows there. There is no lakehouse yet.
- `llama-server` on bob (GPU): OpenAI-compatible at `llama-server.llama-server.svc:8080/v1`,
  `lfm2.5-8b-a1b`.
- `opencode.db` on this workstation (tables `session_v2`, `session_message`, `session_part`);
  Open WebUI memories in bob's Postgres (`openwebui` database); two Veronica ledgers (this
  workstation's `memory/`, the box's `.ledger/`), unsynced.

## Decision

One OpenCode-native estate, three layers.

1. **The stack.** One shared `opencode serve` per machine backs the CLI, Desktop and Android (ruling 1),
   which means two serve classes: the workstation's local serve (this machine, its own sessions, its
   own provider keys) and the cluster serve inside the locked-template workspace (the estate's agent
   sessions). The phone pairs to the cluster serve over **Tailscale**, behind the lab's **OpenBao
   OIDC gate** (`opencode pair`); automation reaches it the way today's T2 checks do (coder ssh
   port-forward with the automation account, or a lab ingress fronted by OpenBao SSO). Android gets
   both paths it can use: OpenBao OIDC for interactive use (a gate in front of the endpoint, the
   `workshop-chat-users`-style group) and a Coder service account like `open-webui` (#680) for
   automation; both credentials live in OpenBao. Open WebUI stays outside the serve: native providers
   and llama only, **dumb** (ruled 2026-12-29; narrowed 2026-12-31, ADR 0106) - no session
spawning, no tools, no code execution in the pod. The one exception is the operator pipe (ADR 0030): operator-only, never in the pod; see ADR 0106. Devcontainer sessions keep their own shared service. The model gateway (`agentgateway`)
   is out **eventually** — until the locked template's egress allow-list is extended, cloud models do
   not work inside the lockbox at all, because the lockbox refuses `api.fireworks.ai` and direct
   OpenBao. Local models come from bob's llama-server; cloud models use each harness's native provider
   keys, which therefore live on the workstation (workstation serve), in the cluster Secret for the
   `coder-workspace` ServiceAccount (the `coder/opencode-local-key-*` pattern) for the lockbox, and in
   Open WebUI's connection settings — never in git, never on the phone.
2. **The record and pipeline.** The register stays the signed record; it never travels to Loki.
   Facilitator conversations are signed as today. OpenCode sessions have no signer today; this
   proposal gives them one at slice 2 — a **node-side relay** with a named service identity, its own
   key in OpenBao, signing `conversation` entries on the harness's behalf (see open question 10).
   **Loki carries labels only** — `harness`, `node`, `kind` — never content, never a session id as a
   label (cardinality); the session id rides in structured metadata on the line. Short retention.
   The **R2 raw zone** (planned) is the retention-bounded home of the content, names and all; it is
   `personal` data, SSO read-gated, TTL-bounded (open question 1), and never feeds the register —
   curation extracts, it does not copy. **Curation jobs** (planned) extract preferences, lessons,
   decisions and friction past the register's name guard into the memory plane, and version training
   rows into the raw zone. The relay reads the harness databases by copy-on-read (copy `opencode.db`
   and its `-wal`/`-shm` to scratch, then query read-only) so a live `opencode` is never opened
   in place; the relay buffers and alerts when Loki is unreachable — a relay outage must not drop
   signed entries.
3. **The memory plane.** One shared curated memory store replaces the scattered copies; GitHub remains
   the source of desired state and policy and never holds memory content; OpenBao holds desired-state
   values. Bridges read and write the three living stores into the plane: `opencode.db`, Open WebUI's
   Postgres memories, and the two Veronica ledgers (the notes-repo bridge now, the context layer when
   D1a lands). Datasets (D2/D4) come last: versioned, built on home compute (bob), served through the
   native providers and llama, not through a gateway.

## The rulings carried in (2026-12-29, this session)

| # | Decision | Ruling |
| --- | --- | --- |
| 1 | serve-scope | One shared `opencode serve` per machine backs CLI, Desktop and Android |
| 2 | serve-host | The serve lives in the Coder lockbox, like the opencode-serve template parameter |
| 3 | serve-auth | Tailscale plus OpenBao auth for the endpoint |
| 4 | devcontainer sessions | Their own shared service; everything exports to the same pipeline |
| 5 | Open WebUI | Stays outside serve; native providers unchanged |
| 6 | android-user | Both: OpenBao OIDC for interactive use, a Coder service account for automation |
| 7 | webui-session | Open WebUI stays dumb: native providers and llama only; no tools, no code execution. Narrowed 2026-12-31: the operator pipe is the one ruled exception (operator-only, never in the pod, verb tiers via the broker) — ADR 0106 |
| 8 | gateway-egress | A locked-template PR extends the egress allow-list to the provider endpoints in use; the gateway retires only after it lands; llama-only in the lockbox until then |
| 9 | raw-zone-retention | Bound at 90 days, SSO-gated reads (taken as recommended) |
| 10 | memory-home | Notes repo now as the bridge; fold into the context layer when D1a lands (taken as recommended) |
| 11 | llama-reach | Ingress or Tailscale route on bob (or LAN bind) so off-cluster harnesses can use local models; verify today's exposure first (taken as recommended) |
| 12 | webui-memories | Bridge Open WebUI Postgres memories into the plane now, behind the name guard (taken as recommended) |
| 13 | opencode-db-retention | Weekly export to the raw zone; rotate the db; verify OpenCode Desktop shares the path (taken as recommended) |
| 14 | spend | Per-provider budgets and the costs store as the meter; accept drift until a central meter exists (taken as recommended) |
| 15 | datasets-now | Slice 4 stays out of this acceptance (taken as recommended) |
| 16 | signer | The relay signs OpenCode `conversation` entries with a named service identity in OpenBao (taken as recommended) |

## Plan (slices, in order)

**Slice 1 — the frame (writing, not build).** Land this proposal; the Operator rules the open
questions; the six standing documents get their deltas (named below); ADRs for the memory plane
location, the register-vs-raw split and lockbox egress. Done when: the six documents describe this
shape and the C4 view in the stack repo is the source of truth.

**Slice 2 — record and pipeline (D4).** Node-side relay with a service identity and its own key;
copy-on-read of the harness databases; Alloy collector; Loki with an allow-list of labels and bounded
retention; the R2 raw zone with TTL and an SSO read gate; curation jobs (name-guard, extraction,
dataset writer); dead-letter and alerting on relay failure; a Velero-backed story for the raw zone is
out of scope (R2 lifecycle rules suffice at this size). Done when: a scripted session in the lockbox
produces, without the lockbox reaching Loki, a signed entry, a content-free Loki line and a raw-zone
row, and `verify` passes on the register.

**Slice 3 — memory plane (D1).** The shared store (notes repo bridge now, context layer when D1a
lands); the three bridges; curation rules and the name guard as code; the two Veronica ledgers fold
into one view. Done when: a preference stated in an OpenCode session is read back by an unrelated
session on the phone, and a friction line logged on the box appears in the workstation's lessons at
the next start.

**Slice 4 — datasets (D2/D4, later).** Versioned training rows in the raw zone; export and curation
tooling; a first supervised run on bob; evaluation harness against the register's records. Done when:
one model trained on the estate's transcripts evaluates better on an estate benchmark than its base,
and serves behind the native providers.

Out of the proposal, tracked in the backlog instead (drafts ready in `proposals/backlog-drafts.md`):
the `agentgateway` decommission and the OpenCode adapter for the component registry. Slice 2 assumes
neither has happened.

## Architecture review (2026-12-29, agent pass)

The stockroom `architecture-review` skill ships in the devhost image, not in this clone; this review
applies the protocol as `docs/proposals/README.md` documents it (verdict, findings, open questions).
Verdict: **fit with changes** (applied).

Findings and fixes:

1. *Loki cardinality.* Session ids as labels would explode Loki. Fixed: labels are `harness`,
   `node`, `kind`; the session id is structured metadata on the line, not a label.
2. *Who signs OpenCode conversations.* The facilitator signs its own; OpenCode has no participant.
   Fixed: slice 2 gives the relay a named service identity; flagged as open question 10 rather than
   smuggled in.
3. *Live `opencode.db` corruption.* Relay must not open it in place. Fixed: copy-on-read, query the
   copy, never the live file (the same discipline as inspecting it today).
4. *Raw zone name handling.* Chipped in only "outputs are name-guarded" before; the raw zone itself
   contains family names. Fixed: stated as `personal`, TTL-bounded, read-gated, never feeding the
   register directly.
5. *Lockbox egress.* "The relay ships" without saying from where. Fixed: relay runs outside the
   lockbox on the node; the lockbox has no route to Loki.
6. *Does not compile against reality.* Workstation topology assumed (workspaces never ran there). Fixed:
   topology stated as verified fact from the homelab's docs; the local Desktop/CLI path was removed;
   the topology open question was replaced by the stated fact (Kata VMs, laptop pool else bob); the
   gateway-egress dependency that fell out of it is now ruled (see rulings).
7. *Post-start behaviour.* Phone reconnects must find serve running. Fixed: stated via the
   `opencode-serve` parameter (#679) and `opencode pair`.
8. *Dead-lettering.* A relay outage would silently drop signed entries. Fixed: buffer + alert in
   slice 2.
9. *Devcontainer drift.* Devcontainer sessions export via their own relay sidecar; same identity,
   same pipeline. Stated, not new.
10. *Extras not numbered.* One open question was added at review; one ruling has since closed the
    gateway-egress question.

Open questions the review added are now closed by ruling: the signer question (ruling 16, the relay
signs as a service identity) and the gateway-egress question (ruling 8). Nothing remains open.

## Open questions

None. Every open question was ruled on 2026-12-29 (the last eight taken as the recommendations, `r`).
The rulings are in the table above. Slice 4 (datasets) is explicitly excluded from this acceptance.

## Consequences

**Easier:** one configuration surface for providers on the workstation; the phone is free once paired;
the record is unforgeable where it matters; memory stops forking across machines; the family chat is
private-by-default (no server-side execution at all); the relay, Loki and the register all co-locate in
the cluster. **Harder:** provider keys must be custody'd in two places (workstation OpenCode auth, cluster
Secret for `coder-workspace`); the lockbox serve is the highest-value target on the cluster (Tailscale +
OpenBao only, never LAN/public); cloud models inside the lockbox stay blocked until the locked template's
egress allow-list is extended (llama-only until then); the raw zone holds family data until retention
runs; costs are unmetered centrally; `opencode.db` grows until rotation exists; two memory philosophies
(signed register vs curated plane) must stay honest about which one is the record.
**To do (slice 1):** land the backlog items for the out-of-proposal work (agentgateway decommission;
the OpenCode registry adapter), then open the slices; the six standing documents change in those PRs.
The proposal itself is accepted and landed with this PR.

## Deltas to the six standing documents (after acceptance)

- `state-of-the-architecture.md`: add the OpenCode stack containers (serve on the lockbox, the gate,
  the relay, the raw zone) and the memory plane; the facilitator row gains the relay signer note.
- `data-inventory.md`: new rows — `opencode.db`, the relay's scratch copies, the raw zone (R2), the
  memory plane (notes repo bridge), Open WebUI Postgres memories, `llama-server` metrics; re-tier
  `opencode.db` exports (tier 3) and the raw zone (tier 3-like, personal).
- `data-flows.md`: the harness → signer → relay → Alloy → Loki → raw zone → curation → plane flow;
  the "record never crosses the perimeter" invariant stated.
- `lifecycles.md`: the raw-zone TTL lifecycle; `opencode.db` export/rotate cadence; relay
  dead-letter ageing.
- `workflows.md`: the curation job lifecycle; the pairing ceremony for a phone.
- `docs/model/c4-*.md`: Level 2 gains the containers above; Level 3 gains the pipeline internals;
  `c4-context.md` unchanged.

## Out of scope

Anything built before acceptance; peitho's own migration; Android internals; Claude Code and Copilot
(the existing adapters are untouched); the family members' names, devices and accounts; deletion of
`agentgateway` manifests (its own migration checklist governs it); backup design for R2 (lifecycle
rules suffice at this size).
