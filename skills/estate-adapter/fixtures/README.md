# Fixtures - the estate adapter contract, by example

Minimal request/response pairs for the estate adapter contract (JSON-RPC 2.0 at `/mcp/v1`, no SSE). They exist so an agent wiring a new harness can check its MCP client against the shape without a cluster. The normative text is the-workshop `docs/architecture/adapter-contract.md` (ADR 0042); the canonical tests are `kubernetes/apps/action-client/test_server.py` there. Where this set and the workshop doc disagree, the workshop wins - file the drift.

Captured from the action client's behaviour at v1.4.0 (2027-01-02). `serverInfo.version` is informational; a conforming adapter is never required to match it. Example values only: no live endpoints, no tokens, no credentials, no personal data.

| File | Wire fact it shows | HTTP status |
|---|---|---|
| `initialize.request.json` / `initialize.response.json` | `initialize`: echoes the client's `protocolVersion`; declares `capabilities: {tools:{}}` and `serverInfo` | 200 |
| `tools-list.request.json` / `tools-list.response.json` | `tools/list`: the closed ten-tool set with `additionalProperties: false` input schemas | 200 |
| `tools-call.storage-stat.request.json` / `tools-call.storage-stat.response.json` | A tier-1 `tools/call` relayed and answered (example payload, not live state) | 200 |
| `tools-call.unknown-tool.response.json` | Unknown tool name -> JSON-RPC error **-32602** (`unknown tool: ...`); HTTP status stays 200 | 200 |
| `tools-call.refusal-403.json` | Caller fails the issuer introspection (role is not admin) -> HTTP **403**, JSON-RPC error **-32001**; one `action_refusal` line on the server log | 403 |

Out of fixture scope (say it plainly, do not fake it): missing/expired bearer (HTTP 401, same -32001 shape); issuer unreachable (HTTP 503); `y`-lane consent - there is no wire check for the per-call `y`, consent is the ceremony in the contract (ADR 0039), enforced by the model honouring the tool descriptions, not by a hidden header; notifications (requests with no `id` are accepted and dropped, HTTP 202, no body); `ping` (empty result).
