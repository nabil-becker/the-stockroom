#!/usr/bin/env bash
# Default options on the base image, which has no opencode: the adapter and the Taskfile are there.
set -e
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "agent-adapter-opencode on PATH" command -v agent-adapter-opencode
check "agent-adapter-opencode is root-owned" bash -c "[ \"\$(stat -c %U \"\$(command -v agent-adapter-opencode)\")\" = root ]"
check "agent-adapter-opencode supports run-once" bash -c "agent-adapter-opencode supports | grep -qx run-once"
check "agent-adapter-opencode start-bg exits 3" bash -c "agent-adapter-opencode start-bg x /tmp; [ \$? -eq 3 ]"
check "jq on PATH" command -v jq
check "no participant component by default" bash -c "! test -e /usr/local/lib/dcf-participant"

reportResults
