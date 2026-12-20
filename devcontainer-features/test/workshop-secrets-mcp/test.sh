#!/bin/bash
# Auto-generated scenario: the workshop-secrets-mcp Feature alone with default options on the
# base image (no openbao Feature, so no bao CLI: the server installs and says so when it needs one).
# Run with:
#   devcontainer features test -f workshop-secrets-mcp --skip-scenarios .
set -e
# shellcheck disable=SC1091  # provided by the devcontainer CLI at test time
source dev-container-features-test-lib

check "venv has the pinned MCP SDK" bash -c "/opt/workshop-secrets-mcp/bin/python -c \"import importlib.metadata as m; print(m.version('mcp'))\" | grep -Fx 2.3.0"
check "server imports against the SDK" /opt/workshop-secrets-mcp/bin/python -c "import mcp.server.mcpserver"
check "server and commands.rules installed" bash -c "test -f /opt/workshop-secrets-mcp/workshop_secrets_mcp.py && test -f /opt/workshop-secrets-mcp/commands.rules"
check "options.env holds the default address and role" bash -c "grep -Fx 'BAO_ADDR=https://openbao.lab.thelizardslut.fans' /opt/workshop-secrets-mcp/options.env && grep -Fx 'WORKSHOP_MCP_K8S_ROLE=coder-workspace' /opt/workshop-secrets-mcp/options.env"
check "WORKSHOP_MCP_DIR set" bash -c "[ \"\$WORKSHOP_MCP_DIR\" = /var/lib/devcontainer-features/workshop-secrets-mcp ]"
check "state folder writable by the user" test -w /var/lib/devcontainer-features/workshop-secrets-mcp
check "--check says why when there is no login" bash -c "out=\$(/opt/workshop-secrets-mcp/bin/python /opt/workshop-secrets-mcp/workshop_secrets_mcp.py --check || true); echo \"\$out\" | grep -F 'login failed'"
check "taskfile registered" test -f /usr/local/share/go-task/includes.d/workshop-secrets-mcp.yml

reportResults
