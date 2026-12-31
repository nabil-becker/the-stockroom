# Ruling 7 is narrowed, not repealed: the operator pipe is the one ruled exception

Status: accepted 2026-12-31 (the Operator, `r` to all eight webui-agency decisions; read back
and confirmed). Amended 2026-12-31: two modes, one exception (the-workshop ADR 0033).
Deciders: the Operator.
Sections 2 and 3 of the OpenCode harness stack proposal
(`../proposals/opencode-harness-stack.md`); relates to ADR 0030 (the-workshop), ADR 0026/0030
(the-workshop) and ADRs 0103 to 0105.

## Context

Ruling 7 (2026-12-29, "the webui-session ruling"): Open WebUI stays dumb — native providers and
llama only, no tools, no code execution in the pod. Its purpose is a strong guarantee for the
household chat: the family can use the chat page without it being an agent, a spend path, or a
cluster tool. It was ruled before the agent-session pipe existed in daily use.

On 2026-12-31 the Operator set a target: give a chat at the chat page real agency, safely, in
the role the CLI/Desktop agent plays — read cluster state, run the record-pipeline probes, and,
with approval, act — by extending the existing agent-session pipe rather than by making the pod
execute anything. The ruling was given as `r` to all eight recommendations presented; this ADR
records the one that narrows a standing ruling.

## Decision

Ruling 7 is narrowed, not repealed.

- Household models keep the ruling in full: native providers and llama only, no tools, no code
  execution in the pod, no path to the operator pipe.
- The agent-session pipe (ADR 0030, the-workshop) is the one ruled exception, and only for the
  operator:
  - it never executes in the open-webui pod; it claims or creates a Kata-locked workspace and
    relays the chat to `opencode serve` inside it;
  - agency comes from the locked template's allow-list and the credential broker (#693,
    the-workshop), never from standing credentials in the pod (the pod keeps only its Coder
    token, as today);
  - tier 1 (read-only) is free; tier 2 (cluster-affecting change, including PR merges) waits
    for the operator's per-call `y` in the chat and runs through the broker; tier 3 (secrets,
    OpenBao/Cloudflare writes, spend, publish) never reaches the webui at all;
  - voice is out of scope until a separate "operator voice" ruling.
- New estates get the supported path via the component registry (the-stockroom#589); the
  registry packaging is not a gate for the build.

## Options considered

- *Amend ruling 7 outright* ("Open WebUI may have tools for approved roles") — dissolves the
  household guarantee that was the point of the ruling; rejected.
- *Narrow ruling 7* (this decision) — keeps the guarantee for every household model, puts the
  agency behind one auditable pipe, and prices it as explicit tiers the broker enforces; chosen.
- *Keep ruling 7 verbatim and build a separate "operator mode" app* — duplicates chat/auth/SSO to
  reach a path that already works; the pipe is the exception either way, so the second app buys
  no boundary the ruling doesn't already give; rejected.

## Consequences

Easier: one auditable exception with explicit verb tiers; the family guarantee unchanged; the
next estate gets the same shape through the registry instead of a repo-local pipe. Harder: two
kinds of chat model at the same URL, which the UI must keep clearly named (the `chat-*` vs
`agent-*` prefixes are the visible boundary); the operator pipe is only as safe as the broker
allow-list it rides - its tier definitions live with the build (the-workshop#1074/#1075), not in
this ADR. Voice agency remains undesigned and stays off.

## Amendment (2026-12-31): two modes, one exception

The workshop build added a second mode to the one ruled exception (nabil-becker/the-workshop,
ADR 0033, rulings 30-43, 2026-12-31; merged #1099): an operator-only "ops tools" chat whose
models are named `ops-*`. It calls only read-only MCP plane tools
(`cluster.applications_status`, `cluster.record_relay_health`) and feeds the results to a normal
completion through the gateway's function-call API. It spawns no workspace; the household models
(`chat-*`) are untouched and ruling 7 stays verbatim. The mechanics live with the build
(projected audience-`mcp-plane` token in the pod, a caller-allow-list row, two NetworkPolicies).
Writes still wait for the broker and a per-call `y`; tier 3 never reaches chat; voice stays off.
This ADR remains the single narrowing record; the deliberately narrow choice of a second mode of
the pipe, rather than a second exception, keeps the household guarantee auditable in one place.

Worked example: a family member picks an `agent-*` model — the admin/operator check refuses them
(they are not the operator, not the admin); their chat cannot reach kubectl, Argo or the broker.
The operator picks the same model — tier 1 answers (e.g. `argocd:status`, read-only); "sync
record-relay" prints the exact command and waits for `y`; the broker runs it only after the
`y`. Nothing executes in the pod either way.

## Change log

- 2026-12-31 proposed and accepted the same day (the Operator, `r` to all). Closes the-stockroom#590.
- 2026-12-31 amendment: two modes, one exception (the-workshop ADR 0033, rulings 30-43; #1099).
