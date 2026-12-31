#!/usr/bin/env bash
set -e
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "agent-adapter-opencode on PATH" command -v agent-adapter-opencode
check "no Taskfile installed" bash -c "! test -e /usr/local/share/go-task/includes.d/opencode.yml"

reportResults
