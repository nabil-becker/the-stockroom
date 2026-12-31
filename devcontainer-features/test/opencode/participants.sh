#!/usr/bin/env bash
# participants: true: the agents command is there beside the adapter it calls for cli: opencode.
set -e
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "agent-adapter-opencode on PATH" command -v agent-adapter-opencode
check "the participant component is installed" test -d /usr/local/lib/dcf-participant

reportResults
