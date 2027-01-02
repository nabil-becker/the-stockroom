---
name: estate-adapter
description: "Use when an agent builds on the estate chat harness or wires an MCP client to the estate (opencode lockbox/devhost first; Open WebUI today via its native connection; Desktop/Android later): how the estate adapter contract works - the /mcp/v1 JSON-RPC 2.0 surface (no SSE), per-call bearer -> issuer introspection (fail closed), the fresh-audience relay, the tier-2 per-call y consent ceremony, the content-free lane_call rail, the estate.help manifest and its canonical-home/pinned-copy single-sourcing, and the conformance checklist with fixtures. Not for: wiring a harness (that is per-harness GitOps), or the route/issuer generalisation for off-cluster harnesses (unstarted, nabil-becker/the-workshop#1195)."
metadata:
  version: "1.0.0"
  tier: primitive
---

# The estate adapter (consumption side)

The estate's agency reaches chat and agents through one thin adapter that relays to the Estate action plane. This skill is the **consumption side** of that adapter's contract. The normative source is the-workshop, `docs/architecture/adapter-contract.md` (https://github.com/nabil-becker/the-workshop/blob/main/docs/architecture/adapter-contract.md); the rulings that shipped it are ADR 0042 there (extends ADR 0034 ruling 7, ADR 0036 decision 5; supersedes nothing). If this skill and the workshop doc ever disagree, the workshop wins - file the drift, do not litigate it here. Wiring a harness is that harness's own GitOps (ADR 0042, ruling 5); this skill wires nothing.

## The contract in one minute

- **MCP surface.** JSON-RPC 2.0 over HTTP at `/mcp/v1`. No SSE. Exactly four methods: `initialize`, `ping`, `tools/list`, `tools/call`. Tool input schemas are closed (`additionalProperties: false`). Unknown tool or schema failure -> `-32602`; unknown method -> `-32601`; notifications (no `id`) are accepted and dropped (HTTP 202); malformed JSON -> `-32700`. `estate.help` is served locally by the adapter; never relayed.
- **Caller identity.** Per-call bearer, introspected at the issuer on **every** call; identity is read from the issuer's answer, never assumed. Fail closed: issuer down, token missing/expired/rejected or role check fails -> refusal (`action_refusal`, content-free), never a silent allow. While ADR 0035 holds (one house, one role), the issuer must answer `role: admin`.
- **Relay.** Each admitted call goes to the plane with a freshly-read, audience-scoped projected token (read per call, short-lived); broker-backed verbs (`github.file_read`, `skills.load`, `github.doc_pr`, `publish.page`) ride a second broker-audience token, likewise fresh. Policy stays in the plane: TokenReview, the fail-closed allow-list, lanes, `lane_call`. The adapter can refuse or relay; it cannot decide.
- **Tier-2 ceremony (ADR 0039).** `github.doc_pr` and `publish.page` are never autonomous: the model shows or names the exact payload, the user's explicit per-call `y` authorises exactly that one call, and an unrecordable call does not run. A `y` is never a presumed yes, never a category of calls.
- **The rail.** `lane_call` is content-free: `verb`, `caller`, `outcome`, `duration`, `ts` - plus exactly two opaque ids per ADR 0041 (`chat_id`, `message_id` from the forwarded `X-OpenWebUI-*` headers). Never arguments, never content, never results.
- **estate.help and single-sourcing.** The manifest text's canonical home is this repo: `references/help-text.md` (ruling 12 of ADR 0042); the action client's `HELP_TEXT` is a pinned copy, marked as such. Sync is a build-time drift check, ruled 2027-01-02: the workshop commits a byte-identical copy plus a pin file (`help-text.ref`) naming this file at a commit sha, and the action client's image build fails when the copies drift (offline check) or when the pinned file here differs from the workshop copy (pinned fetch, fail closed). No request-time fetch, no network in the relay; the copies are never kept consistent by hand.
- **Never.** No merging anywhere, ever; no default-branch pushes; no secrets; no OpenBao as a tool surface; no R2 object contents (ADR 0040); no public publishing (ADR 0038); no arguments or content on any log rail.

## Conformance checklist

A harness or adapter conforms when all of these hold (`fixtures/` is the executable half of this list; the canonical suite is the-workshop's `kubernetes/apps/action-client/test_server.py`):

1. Speaks exactly the four methods, with closed schemas and the error codes above; drops notifications; refuses oversize bodies before parsing.
2. Introspects the per-call bearer at the issuer on every call; **fails closed** on any doubt; prints exactly one `action_refusal` per refusal; never silently allows.
3. Requires `role: admin` (while ADR 0035 holds) or the analogous fail-closed check its own issuer defines; the check result is never cached across calls.
4. Relays with a fresh audience-scoped projected token read per call; sends `tools/call` unchanged; never holds or mints a credential; broker verbs ride the broker-audience token.
5. Gates every tier-2 verb on an explicit per-call `y` for exactly the shown payload; logs tier-2 calls content-free; refuses to run when the register cannot record (ADR 0039 decision 2).
6. Keeps `lane_call` content-free: the five fields plus at most the two ADR 0041 opaque ids; never arguments; never content.
7. Serves `estate.help` locally (or a marked pinned copy) and never presents it as fetched at request time.
8. Passes the fixtures: `initialize`, `tools/list` (the closed ten), `tools/call storage.stat`, unknown tool -> `-32602`, non-admin -> HTTP 403 with `-32001` (see `fixtures/`).
9. Never merges, never pushes a default branch, never touches tier 3, never logs content.

Scope note: v2 scope is lockbox/devhost opencode (ADR 0042, ruling 9); other harnesses are this contract's audience but separate slices. Do not build wiring from this skill.

## Pointers

- Normative: the-workshop `docs/architecture/adapter-contract.md` (link above); rulings in ADR 0042; ADRs 0034, 0036, 0037, 0038, 0039, 0040, 0041.
- Executing copy: the-workshop `kubernetes/apps/action-client/` (`server.py`, `test_server.py`); the text it serves is pinned to `references/help-text.md` here via the workshop's `help-text.ref` pin file and the image build's drift check.
- Canonical help text: `references/help-text.md` next to this file - byte-identical to `HELP_TEXT` in the workshop's `server.py`; edit it here first, then the workshop pin-bump flow follows.
- Fixtures: `fixtures/` next to this file (request/response JSON and refusal cases; no endpoints, no tokens).
- The other chat-side recipe: `chat-page` (publishing a visual answer from a chat session).
