# Changelog

## [1.0.0] - 2027-01-02

- New skill: the consumption side of the estate adapter contract - the short summary (MCP surface at `/mcp/v1`, JSON-RPC 2.0, no SSE; per-call bearer -> issuer introspection, fail closed, `role: admin` while ADR 0035 holds; fresh-audience relay; tier-2 per-call `y` ceremony, ADR 0039; content-free `lane_call` rail with the two ADR 0041 opaque ids; `estate.help` canonical home is the-stockroom with a marked pinned copy in the action client, sync mechanism open per ADR 0042) and a link to the-workshop `docs/architecture/adapter-contract.md` as the normative source. Conformance checklist plus fixtures (initialize, tools/list, storage.stat call, unknown tool -32602, non-admin refusal 403/-32001). Public, no secrets; never authoritative over the workshop doc; wires nothing (wiring stays per-harness GitOps, ADR 0042). v2 scope: lockbox/devhost opencode first (ADR 0042, ruling 9).
