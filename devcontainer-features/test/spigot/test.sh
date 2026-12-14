#!/bin/bash
# Auto-generated scenario: the spigot Feature alone with its default options on the base image
# (register-engine is not installed, so it creates the types folder).
# Run with:
#   devcontainer features test -f spigot --skip-scenarios .
set -e
# shellcheck disable=SC1091  # provided by the devcontainer CLI at test time
source dev-container-features-test-lib

check "the type is installed" test -f /usr/local/lib/register-engine/types.d/spigot.py
check "the type is root-owned" bash -c "[ \"\$(stat -c %U /usr/local/lib/register-engine/types.d/spigot.py)\" = root ]"
check "the Taskfile is in the go-task includes" test -f /usr/local/share/go-task/includes.d/spigot.yml

reportResults
