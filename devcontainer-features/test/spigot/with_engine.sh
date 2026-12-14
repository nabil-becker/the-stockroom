#!/bin/bash
# Scenario 'with_engine' (see scenarios.json): go-task, register-engine and spigot, remoteUser=vscode.
# The engine lists the type and a dropped entry is stored; the tasks run as the non-root user.
set -e
# shellcheck disable=SC1091  # provided by the devcontainer CLI at test time
source dev-container-features-test-lib

registry=/usr/local/share/go-task/features.yml
check "runs as non-root" bash -c "[ \"\$(id -u)\" != 0 ]"
check "register-engine lists the spigot type, given by the spigot Feature" bash -c "register-engine types | grep -w spigot | grep -q spigot"
check "spigot:version runs" bash -c "task -t $registry spigot:version | grep -qw spigot"
check "spigot:example prints a JSON entry" bash -c "task -t $registry spigot:example | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d[\"kind\"] == \"entry\"'"

reportResults
