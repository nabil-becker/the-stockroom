#!/bin/bash
# Scenario 'no_taskfile' (see scenarios.json): installTaskfile=false installs no Taskfile; the type is still there.
set -e
# shellcheck disable=SC1091  # provided by the devcontainer CLI at test time
source dev-container-features-test-lib

check "no Taskfile is installed" bash -c "! test -e /usr/local/share/go-task/includes.d/spigot.yml"
check "the type is installed" test -f /usr/local/lib/register-engine/types.d/spigot.py

reportResults
