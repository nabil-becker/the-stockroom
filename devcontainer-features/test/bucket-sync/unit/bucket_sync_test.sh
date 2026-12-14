#!/usr/bin/env bash
# Docker-free tests of the bucket-sync Feature (src/bucket-sync): the push-and-prune decision
# against a fake remote, rclone's local backend, so no cloud and no credentials are involved. Covers
# the retention boundary, a dry run that changes nothing, idempotence, a failed upload or an
# unconfirmed file pruning nothing (non-zero exit), a remote that is never deleted from or
# overwritten, and credentials staying out of the output. Part of `task lint`
# (`task test:bucket-sync-unit`). Needs rclone.
set -u
exec </dev/null

here="$(cd "$(dirname "$0")" && pwd)"
tool="${BUCKET_SYNC_BIN:-$here/../../../src/bucket-sync/bucket-sync.sh}"
command -v rclone >/dev/null 2>&1 || {
  # The lint toolchain does not carry rclone; the with_tasks scenario runs this file against the installed command.
  echo "bucket-sync unit tests skipped: rclone not installed"
  exit 0
}

T="$(mktemp -d)"
trap 'chmod -R u+rwx "$T" 2>/dev/null; rm -rf "$T"' EXIT
# No rclone config of the user's may leak into the tests.
export RCLONE_CONFIG="$T/none.conf"
export HOME="$T/home"
mkdir -p "$HOME"

fail=0
ok() { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fail=1; }
expect() { # <name> <command...>: the command must succeed
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then ok "$name"; else bad "$name"; fi
}
expect_not() { # <name> <command...>: the command must fail
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then bad "$name"; else ok "$name"; fi
}
bs() { bash "$tool" "$@"; }

new() { # <case>: a fresh source folder with an old and a recent file
  S="$T/$1/src"; D="$T/$1/dest"
  mkdir -p "$S/sub" "$D"
  echo old > "$S/old.txt";        touch -d '40 days ago' "$S/old.txt"
  echo mid > "$S/sub/mid.txt";    touch -d '31 days ago' "$S/sub/mid.txt"
  echo edge > "$S/edge.txt";      touch -d '29 days ago' "$S/edge.txt"
  echo new > "$S/new.txt"
}

echo "== push, confirm, prune"
new basic
out="$(bs push "$S" "$D" 2>&1)"; rc=$?
if [ "$rc" -eq 0 ]; then ok "a push exits 0"; else bad "a push exits 0 ($rc)"; fi
expect "every file reached the remote" bash -c "cd '$S/..' && [ -f dest/old.txt ] && [ -f dest/sub/mid.txt ] && [ -f dest/edge.txt ] && [ -f dest/new.txt ]"
expect_not "an old confirmed file is pruned" test -e "$S/old.txt"
expect_not "an old confirmed file in a subfolder is pruned" test -e "$S/sub/mid.txt"
expect "a file younger than the retention is kept" test -f "$S/edge.txt"
expect "a recent file is kept" test -f "$S/new.txt"
if grep -q 'pruned 2 file(s) older than 30 day(s); kept 2' <<< "$out"; then ok "the summary counts"; else bad "the summary counts: $out"; fi

echo "== idempotent"
before="$(cd "$T/basic" && find . -type f | sort | xargs sha256sum)"
bs push "$S" "$D" >/dev/null 2>&1; rc=$?
after="$(cd "$T/basic" && find . -type f | sort | xargs sha256sum)"
if [ "$rc" -eq 0 ] && [ "$before" = "$after" ]; then ok "a second run exits 0 and changes nothing"; else bad "a second run changed something (rc $rc)"; fi

echo "== retention option"
new ret
bs push --retention-days 35 "$S" "$D" >/dev/null 2>&1
expect_not "retention 35 prunes the 40-day file" test -e "$S/old.txt"
expect "retention 35 keeps the 31-day file" test -f "$S/sub/mid.txt"
new ret0
bs push --retention-days 0 "$S" "$D" >/dev/null 2>&1
expect_not "retention 0 prunes every confirmed file" test -e "$S/new.txt"
new retenv
BUCKET_SYNC_RETENTION_DAYS=35 bs push "$S" "$D" >/dev/null 2>&1
expect "the environment sets the default retention" test -f "$S/sub/mid.txt"
new nop
bs push --no-prune "$S" "$D" >/dev/null 2>&1
expect "--no-prune uploads" test -f "$D/old.txt"
expect "--no-prune keeps everything" test -f "$S/old.txt"
expect_not "a non-numeric retention is a usage error" bs push --retention-days soon "$S" "$D"
if bs push --retention-days soon "$S" "$D" >/dev/null 2>&1; [ $? -eq 2 ]; then ok "usage error exits 2"; else bad "usage error exits 2"; fi

echo "== dry run"
new dry
bs push --dry-run "$S" "$D" > "$T/dry.out" 2>&1; rc=$?
if [ "$rc" -eq 0 ]; then ok "a dry run exits 0"; else bad "a dry run exits 0 ($rc)"; fi
expect "a dry run deletes nothing locally" test -f "$S/old.txt"
expect_not "a dry run uploads nothing" test -e "$D/old.txt"
if grep -q 'would upload old.txt first' "$T/dry.out"; then ok "a dry run says what would be uploaded first"; else bad "a dry run says what would be uploaded first"; fi
bs push "$S" "$D" >/dev/null 2>&1
mkdir -p "$S/sub"; echo old2 > "$S/old2.txt"; touch -d '40 days ago' "$S/old2.txt"
bs push --dry-run "$S" "$D" > "$T/dry2.out" 2>&1
grep -q 'would upload old2.txt first' "$T/dry2.out" && expect "a dry run keeps the file it would prune later" test -f "$S/old2.txt"
new dry3
bs push --no-prune "$S" "$D" >/dev/null 2>&1
bs push --dry-run "$S" "$D" > "$T/dry3.out" 2>&1
if grep -q 'would prune old.txt' "$T/dry3.out"; then ok "a dry run lists what it would prune"; else bad "a dry run lists what it would prune"; fi
expect "a dry run after confirmation still deletes nothing" test -f "$S/old.txt"

echo "== a failed or unconfirmed upload prunes nothing"
new fail
echo different > "$D/old.txt"
bs push "$S" "$D" >/dev/null 2>&1; rc=$?
if [ "$rc" -ne 0 ]; then ok "a remote file with other content is a failure (non-zero)"; else bad "a differing remote file exited 0"; fi
expect "nothing is pruned after a failure" bash -c "[ -f '$S/old.txt' ] && [ -f '$S/sub/mid.txt' ]"
if [ "$(cat "$D/old.txt")" = different ]; then ok "the remote file is never overwritten"; else bad "the remote file was overwritten"; fi
new unwritable
chmod 555 "$D"
if [ "$(id -u)" -ne 0 ]; then
  bs push "$S" "$D" >/dev/null 2>&1; rc=$?
  if [ "$rc" -ne 0 ]; then ok "an upload that cannot be written exits non-zero"; else bad "an unwritable remote exited 0"; fi
  expect "nothing is pruned when the upload fails" test -f "$S/old.txt"
fi
chmod 755 "$D"
new badremote
bs push "$S" "nosuchremote:bucket/x" >/dev/null 2>&1; rc=$?
if [ "$rc" -ne 0 ]; then ok "an unknown remote exits non-zero"; else bad "an unknown remote exited 0"; fi
expect "nothing is pruned for an unknown remote" test -f "$S/old.txt"

echo "== the remote is never deleted from"
new keep
echo "remote only" > "$D/only-remote.txt"
mkdir -p "$D/extra"; echo x > "$D/extra/y.txt"
bs push "$S" "$D" >/dev/null 2>&1
expect "a file that is only on the remote stays" test -f "$D/only-remote.txt"
expect "a remote folder that is not local stays" test -f "$D/extra/y.txt"

echo "== a destination that feeds itself is refused"
new self
bs push "$S" "$S/sub" >/dev/null 2>&1; rc=$?
if [ "$rc" -eq 2 ]; then ok "a destination inside the source exits 2"; else bad "destination inside the source: $rc"; fi
bs push "$S" "$T/self" >/dev/null 2>&1; rc=$?
if [ "$rc" -eq 2 ]; then ok "a destination holding the source exits 2"; else bad "destination holding the source: $rc"; fi
expect "the source is untouched" test -f "$S/old.txt"

echo "== credentials stay out of the output"
new cred
secret="s3cr3t-$RANDOM-value"
out="$(RCLONE_CONFIG_FAKE_TYPE=local RCLONE_CONFIG_FAKE_SECRET_ACCESS_KEY="$secret" bs push "$S" "fake:$D" 2>&1)"
if grep -q 'pruned 2 file' <<< "$out"; then ok "the run with a credential in the environment worked"; else bad "the run with a credential failed: $out"; fi
if grep -q "$secret" <<< "$out"; then bad "a credential was printed"; else ok "a credential in the environment is never printed"; fi
new envremote
RCLONE_CONFIG_FAKE_TYPE=local bs push "$S" "fake:$D" >/dev/null 2>&1
expect "a remote defined only in the environment works" test -f "$D/old.txt"

exit "$fail"
