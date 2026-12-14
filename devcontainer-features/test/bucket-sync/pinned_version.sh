#!/bin/bash
# Scenario 'pinned_version' (see scenarios.json): rcloneVersion=1.75.1, a version not pinned in the
# Feature's rclone-checksums.txt, so the install verified it against the release's SHA256SUMS;
# retentionDays=7.
set -e
# shellcheck disable=SC1091  # provided by the devcontainer CLI at test time
source dev-container-features-test-lib

check "rclone 1.75.1 installed" bash -c "rclone version | sed -n 1p | grep -Fx 'rclone v1.75.1'"
check "the retention option is baked" grep -qx 'RETENTIONDAYS=7' /usr/local/share/bucket-sync-feature/options.env
# shellcheck disable=SC2016  # expansion is meant to happen inside the inner bash
check "runs as non-root user" bash -c '[ "$(id -u)" -ne 0 ] && rclone version >/dev/null'

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/src"
echo one > "$work/src/a.txt"
touch -d '8 days ago' "$work/src/a.txt"
echo two > "$work/src/b.txt"
touch -d '6 days ago' "$work/src/b.txt"
check "the baked retention of 7 days prunes only the 8-day-old file" bash -c "bucket-sync push '$work/src' '$work/dest' && ! test -e '$work/src/a.txt' && test -f '$work/src/b.txt'"

reportResults
