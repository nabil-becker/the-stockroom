#!/bin/bash
# Scenario 'with_tasks' (see scenarios.json): go-task and bucket-sync, remoteUser=vscode. The tasks
# resolve through the registry and the command works as non-root.
set -e
# shellcheck disable=SC1091  # provided by the devcontainer CLI at test time
source dev-container-features-test-lib

check "taskfile registered" test -f /usr/local/share/go-task/includes.d/bucket-sync.yml
check "the registry lists bucket-sync" grep -q '^  bucket-sync:' /usr/local/share/go-task/features.yml
# shellcheck disable=SC2016  # expansion is meant to happen inside the inner bash
check "runs as non-root user" bash -c '[ "$(id -u)" -ne 0 ] && bucket-sync version >/dev/null'
check "task bucket-sync:version works" bash -c "task -t /usr/local/share/go-task/features.yml bucket-sync:version | grep -F bucket-sync"

check "the push task renders the dry-run flag" bash -c "task -t /usr/local/share/go-task/features.yml -n bucket-sync:push SRC=a DEST=b DRY_RUN=true RETENTION_DAYS=7 2>&1 | grep -F -- 'bucket-sync push --dry-run --retention-days 7'"
check "the push task needs SRC and DEST" bash -c "! task -t /usr/local/share/go-task/features.yml bucket-sync:push"
check "the unit tests pass against the installed command" env BUCKET_SYNC_BIN=/usr/local/bin/bucket-sync bash unit/bucket_sync_test.sh

reportResults
