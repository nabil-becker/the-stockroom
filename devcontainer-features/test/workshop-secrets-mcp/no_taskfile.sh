#!/bin/bash
# Scenario 'no_taskfile' (see scenarios.json): installTaskfile=false leaves no Taskfile behind.
set -e
# shellcheck disable=SC1091  # provided by the devcontainer CLI at test time
source dev-container-features-test-lib

check "server installed" test -f /opt/workshop-secrets-mcp/workshop_secrets_mcp.py
check "taskfile absent" bash -c "! test -e /usr/local/share/go-task/includes.d/workshop-secrets-mcp.yml"

reportResults
