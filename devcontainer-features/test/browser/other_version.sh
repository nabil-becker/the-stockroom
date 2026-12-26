#!/bin/bash
# Scenario 'other_version' (see scenarios.json): version=12.0.0, not the locked one, remoteUser=vscode.
set -e
# shellcheck disable=SC1091  # provided by the devcontainer CLI at test time
source dev-container-features-test-lib

check "mmdc 12.0.0 installed" bash -c "mmdc --version | grep -qx '12.0.0'"
# shellcheck disable=SC2016  # expansion is meant to happen inside the inner bash
check "renders as non-root user" bash -c '[ "$(id -u)" -ne 0 ] && d=$(mktemp -d) && printf "flowchart LR\n  A --> B\n" > "$d/a.mmd" && mmdc -q -i "$d/a.mmd" -o "$d/a.png" && test -s "$d/a.png"'

reportResults
