#!/bin/bash
# Auto-generated scenario: the browser Feature with default options. Run with:
#   devcontainer features test -f browser --skip-scenarios .
set -e
# shellcheck disable=SC1091  # provided by the devcontainer CLI at test time
source dev-container-features-test-lib

check "mmdc is on PATH" command -v mmdc
check "mmdc reports the locked version" bash -c "mmdc --version | grep -qx '12.2.0'"
check "chrome-headless-shell reports its version" bash -c "chrome-headless-shell --version | grep -F 'Chrome for Testing 158.0.8127.88'"
# shellcheck disable=SC2016  # expansion is meant to happen inside the inner bash
check "wrappers are root-owned" bash -c '[ "$(stat -c %U /usr/local/bin/mmdc)" = root ] && [ "$(stat -c %U /usr/local/bin/chrome-headless-shell)" = root ]'
check "private node present" test -x /opt/browser/node/bin/node
check "node not on PATH" bash -c "! command -v node"
check "npm removed from the private node" bash -c "! test -e /opt/browser/node/bin/npm"
check "PUPPETEER_EXECUTABLE_PATH points at the browser" bash -c "[ \"\$PUPPETEER_EXECUTABLE_PATH\" = /usr/local/bin/chrome-headless-shell ]"
check "renders a PNG" bash -c "d=\$(mktemp -d) && printf 'flowchart LR\n  A --> B\n' > \$d/a.mmd && mmdc -q -i \$d/a.mmd -o \$d/a.png && test -s \$d/a.png"
check "renders an SVG" bash -c "d=\$(mktemp -d) && printf 'flowchart LR\n  A --> B\n' > \$d/a.mmd && mmdc -q -i \$d/a.mmd -o \$d/a.svg && grep -q '<svg' \$d/a.svg"

check "taskfile registered" test -f /usr/local/share/go-task/includes.d/browser.yml

reportResults
