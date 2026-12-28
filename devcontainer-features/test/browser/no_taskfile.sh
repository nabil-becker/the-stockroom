#!/bin/bash
# Scenario 'no_taskfile' (see scenarios.json): installTaskfile=false.
set -e
# shellcheck disable=SC1091  # provided by the devcontainer CLI at test time
source dev-container-features-test-lib

check "mmdc still installed" command -v mmdc
check "taskfile not registered" bash -c "! test -e /usr/local/share/go-task/includes.d/browser.yml"

reportResults
