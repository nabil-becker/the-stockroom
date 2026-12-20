## How it fits

```text
  agent (Copilot CLI / Claude)
        | stdio MCP
        v
  /opt/workshop-secrets-mcp  (server + venv)
        | bao CLI  (from the openbao Feature)
        v
  OpenBao  secret/agent/*   <- login: 1 Kubernetes ServiceAccount, 2 AppRole files
```

| Data | Where it lives | Storage tier |
| --- | --- | --- |
| Server, venv, `options.env`, `commands.rules` | `/opt/workshop-secrets-mcp` (image layer) | 4 working set |
| Cached token, audit log | `/var/lib/devcontainer-features/workshop-secrets-mcp` (no volume) | 4 working set |
| Secret values | OpenBao `secret/agent/*` (never on disk here) | n/a |

Tiers are the four of ADR 0045: 1 git, 2 shared folder, 3 personal folder, 4 working set (rebuildable only).

Used in: none yet

## What it is

An MCP server that lets an agent *use* a secret without *seeing* it. The tool
`run_with_secret` runs an allow-listed command with the secret in its
environment and returns only the masked output. Secret values are never returned.
Adopting it in a repository (Feature entry plus `mcp.json`) is a separate change.

## What it installs and how it is verified

- Python venv at `/opt/workshop-secrets-mcp` with `mcp==<mcpVersion>` from PyPI
  (exact pin; not hash-verified).
- `workshop_secrets_mcp.py`, `commands.rules` and `options.env` beside it.
- A state folder, mode 1777, at `/var/lib/devcontainer-features/workshop-secrets-mcp`
  (`WORKSHOP_MCP_DIR`). No volume and no mount, so it works under Envbuilder.
- Falls back to apt for `python3` and `python3-venv` when missing.

Checked by `task test:workshop-secrets-mcp-unit` (88 checks) and the container tests.

## Options

| Option | Default | Meaning |
| --- | --- | --- |
| `baoAddr` | `https://openbao.lab.thelizardslut.fans` | OpenBao address (`BAO_ADDR` overrides) |
| `k8sRole` | `coder-workspace` | Kubernetes auth role (`WORKSHOP_MCP_K8S_ROLE` overrides) |
| `mcpVersion` | `2.3.0` | MCP SDK version |
| `installTaskfile` | `true` | Register the Feature's Taskfile |

## Login: two paths

1. **Kubernetes ServiceAccount** (tried first). If
   `/var/run/secrets/kubernetes.io/serviceaccount/token` exists (override with
   `WORKSHOP_MCP_K8S_TOKEN`), it runs `bao write auth/kubernetes/login role=<k8sRole> jwt=@<file>`.
   The JWT is passed as a file, never on the command line. From a Coder workspace
   this returns policies `agent-metadata`, `github-agent`, `mcp-runner` with a
   1 hour lease; the subject is `system:serviceaccount:coder:coder-workspace`.
2. **AppRole files** (fallback) in the state folder.

If both fail the error names both options. Tokens are cached until near expiry.
Neither token values nor bao output appear in errors or the audit log.

## Threat model

- Secret values are never returned to the agent.
- Output masking stops accidents; it does not stop a hostile agent that can run
  arbitrary allowed commands.
- The real boundary is what sits under `secret/agent/` and the `mcp-runner` policy.
- Put only what the agent may use there.
- Commands are limited by `commands.rules`; every call is audited without values.

## Use it

```json
"features": {
  "ghcr.io/nabil-becker/devcontainer-features/openbao:1": {},
  "ghcr.io/nabil-becker/devcontainer-features/workshop-secrets-mcp:1": {}
}
```

Copilot CLI, `.github/mcp.json`:

```json
{
  "mcpServers": {
    "workshop-secrets": {
      "type": "local",
      "command": "/opt/workshop-secrets-mcp/bin/python",
      "args": ["/opt/workshop-secrets-mcp/workshop_secrets_mcp.py"],
      "tools": ["*"]
    }
  }
}
```

Claude, `.mcp.json`:

```json
{
  "mcpServers": {
    "workshop-secrets": {
      "type": "stdio",
      "command": "/opt/workshop-secrets-mcp/bin/python",
      "args": ["/opt/workshop-secrets-mcp/workshop_secrets_mcp.py"]
    }
  }
}
```

Check the login: `task workshop-secrets-mcp:check` (prints path, policies, lease; never a token).

## Pairs with

`openbao` brings the `bao` CLI the server calls. Without it the server installs
and says so when it needs a login.

## Limits

No live-client or Envbuilder test is part of this Feature's CI. The cost is nil:
no paid service.

## Why it exists

The home workshop runs this server from a repo checkout. Sharing it as a Feature
lets any repository use it, and the Kubernetes login removes the need for
AppRole files in Coder workspaces.

## Version and upgrade

Starts at 1.0.0. Bump `mcpVersion` to move the SDK; rebuild the container.
