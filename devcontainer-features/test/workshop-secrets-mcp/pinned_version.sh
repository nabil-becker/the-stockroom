#!/bin/bash
# Scenario 'pinned_version' (see scenarios.json): mcpVersion=2.2.0, baoAddr, k8sRole, remoteUser=vscode.
set -e
# shellcheck disable=SC1091  # provided by the devcontainer CLI at test time
source dev-container-features-test-lib

check "mcp 2.2.0 installed" bash -c "/opt/workshop-secrets-mcp/bin/python -c \"import importlib.metadata as m; print(m.version('mcp'))\" | grep -Fx 2.2.0"
check "options land in options.env" bash -c "grep -Fx 'BAO_ADDR=https://bao.example.test' /opt/workshop-secrets-mcp/options.env && grep -Fx 'WORKSHOP_MCP_K8S_ROLE=other-role' /opt/workshop-secrets-mcp/options.env"
# shellcheck disable=SC2016  # expansion is meant to happen inside the inner bash
check "runs as non-root user and sees the options" bash -c '[ "$(id -u)" -ne 0 ] && /opt/workshop-secrets-mcp/bin/python -c "import sys; sys.path.insert(0, \"/opt/workshop-secrets-mcp\"); import workshop_secrets_mcp as m; assert m.BAO_ADDR == \"https://bao.example.test\" and m.K8S_ROLE == \"other-role\""'

reportResults
