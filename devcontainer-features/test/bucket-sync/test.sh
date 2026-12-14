#!/bin/bash
# Auto-generated scenario: the bucket-sync Feature with default options. Run with:
#   devcontainer features test -f bucket-sync --skip-scenarios .
set -e
# shellcheck disable=SC1091  # provided by the devcontainer CLI at test time
source dev-container-features-test-lib

check "bucket-sync is on PATH" command -v bucket-sync
check "bucket-sync is root-owned" bash -c "[ \"\$(stat -c %U /usr/local/bin/bucket-sync)\" = root ]"
check "bucket-sync reports its version" bash -c "bucket-sync version | grep -qE '^bucket-sync [0-9]+\\.[0-9]+\\.[0-9]+\$'"
check "rclone installed at the pinned default" bash -c "rclone version | sed -n 1p | grep -Fx 'rclone v1.75.2'"
check "the default retention is baked" grep -qx 'RETENTIONDAYS=30' /usr/local/share/bucket-sync-feature/options.env
check "taskfile registered" test -f /usr/local/share/go-task/includes.d/bucket-sync.yml

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/src"
echo one > "$work/src/a.txt"
touch -d '40 days ago' "$work/src/a.txt"
echo two > "$work/src/b.txt"
check "a push to a local remote exits 0" bash -c "bucket-sync push '$work/src' '$work/dest'"
check "the copy is on the remote" test -f "$work/dest/a.txt"
check "the old confirmed file is pruned" bash -c "! test -e '$work/src/a.txt'"
check "the recent file is kept" test -f "$work/src/b.txt"

reportResults
