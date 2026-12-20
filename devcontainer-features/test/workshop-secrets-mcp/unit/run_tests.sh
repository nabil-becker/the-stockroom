#!/usr/bin/env bash
# Docker-free tests of the workshop-secrets-mcp Feature. Runs, in order:
#   test_feature.py   install.sh into a throwaway root (python3 only)
#   test_login.py     the Kubernetes and AppRole logins against a fake bao (python with mcp)
#   test_server.py    the tools, masking, rules and MCP protocol against a throwaway OpenBao
#                     dev server (python with mcp, the bao CLI, jq)
# The python with the mcp 2.x SDK is WORKSHOP_MCP_TEST_PYTHON, else python3 when it has mcp; without
# one the two mcp tests are skipped and said. A missing bao or jq skips test_server.py, said.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
py="${WORKSHOP_MCP_TEST_PYTHON:-python3}"

python3 -I "$here/test_feature.py"

if ! "$py" -c 'import mcp.server.mcpserver' >/dev/null 2>&1; then
  echo "SKIP test_login.py and test_server.py: no python with the mcp 2.x SDK (set WORKSHOP_MCP_TEST_PYTHON)"
  exit 0
fi
"$py" -I "$here/test_login.py"

for tool in bao jq; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "SKIP test_server.py: $tool not found"
    exit 0
  fi
done

work="$(mktemp -d)"
bao_pid=""
cleanup() {
  if [ -n "$bao_pid" ]; then kill "$bao_pid" 2>/dev/null || true; fi
  rm -rf "$work"
}
trap cleanup EXIT

port="$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')"
export BAO_ADDR="http://127.0.0.1:$port"
BAO_TOKEN=root bao server -dev -dev-root-token-id=root -dev-listen-address="127.0.0.1:$port" >"$work/bao.log" 2>&1 &
bao_pid=$!
for _ in $(seq 1 50); do
  if bao status >/dev/null 2>&1; then break; fi
  sleep 0.2
done

mkdir -p "$work/state" "$work/tmp"
chmod 700 "$work/state"
export TMPDIR="$work/tmp"
export BAO_TOKEN=root
bao policy write agent-metadata - >/dev/null <<'HCL'
path "secret/metadata/*" {
  capabilities = ["read", "list"]
}
HCL
bao policy write mcp-runner - >/dev/null <<'HCL'
path "secret/data/agent/*" {
  capabilities = ["read"]
}
path "secret/metadata/agent/*" {
  capabilities = ["read", "list"]
}
HCL
bao auth enable approle >/dev/null
bao write auth/approle/role/mcp-runner token_policies=agent-metadata,mcp-runner token_ttl=1h >/dev/null
bao read -field=role_id auth/approle/role/mcp-runner/role-id >"$work/state/mcp-role-id"
bao write -f -field=secret_id auth/approle/role/mcp-runner/secret-id >"$work/state/mcp-secret-id"
chmod 600 "$work/state/mcp-secret-id"

bao kv put -mount=secret agent/github token=ghp_test_value_1234567890 >/dev/null
printf -- '-----BEGIN KEY-----\nline-one-of-the-key\nline-two-of-the-key\n-----END KEY-----\n' >"$work/pem"
bao kv put -mount=secret agent/key pem=@"$work/pem" >/dev/null
bao kv put -mount=secret agent/locked token=locked_value_123456 >/dev/null
bao kv metadata put -mount=secret -custom-metadata='commands=*,!printenv' agent/locked >/dev/null
bao kv put -mount=secret agent/short v=abc >/dev/null
bao kv put -mount=secret cluster/coder/coder-workspace-github-pat token=cluster_value_123456 >/dev/null

# The server must work with its AppRole alone, not the root token.
unset BAO_TOKEN
WORKSHOP_MCP_DIR="$work/state" "$py" -I "$here/test_server.py"
