#!/usr/bin/env bash
# bucket-sync: push a folder to an S3-compatible bucket (or any rclone remote), then prune the local
# copies that are older than the retention and confirmed on the remote. The bucket is a sync
# target, never a source of truth: nothing is ever deleted or overwritten on the remote.
# See the Feature's NOTES.md. Installed as /usr/local/bin/bucket-sync.
set -uo pipefail

FEATURE_VERSION=unknown
share=/usr/local/share/bucket-sync-feature
# shellcheck disable=SC1091  # written by install.sh from the Feature options
[ -r "$share/options.env" ] && . "$share/options.env"
RETENTION_DEFAULT="${RETENTIONDAYS:-30}"
[ -n "${BUCKET_SYNC_RETENTION_DAYS:-}" ] && RETENTION_DEFAULT="$BUCKET_SYNC_RETENTION_DAYS"

usage() {
  cat <<'EOF'
usage: bucket-sync push [--dry-run] [--retention-days N | --no-prune] <folder> <remote:path>
       bucket-sync version

push   Copy <folder> to <remote:path> (any rclone remote, for an R2 or S3 bucket for example
       `r2:my-bucket/spigot`), confirm every local file against the remote copy by checksum (by
       size where the remote has no common hash), then delete the local files that are confirmed
       and older than the retention. Nothing is deleted or overwritten on the remote: a local file
       that differs from a remote file of the same name is a failure.

--dry-run           Change nothing, locally or remotely; say what would be uploaded and pruned.
--retention-days N  Prune confirmed files whose modification time is older than N days (default
                    30, or BUCKET_SYNC_RETENTION_DAYS). 0 prunes every confirmed file.
--no-prune          Upload and confirm only.

Credentials come only from rclone's own configuration: RCLONE_CONFIG or the environment, for example
RCLONE_CONFIG_R2_TYPE=s3 RCLONE_CONFIG_R2_PROVIDER=Cloudflare RCLONE_CONFIG_R2_ACCESS_KEY_ID=...
RCLONE_CONFIG_R2_SECRET_ACCESS_KEY=... RCLONE_CONFIG_R2_ENDPOINT=... for a remote named r2. They are
never read, printed or logged by bucket-sync.

Exit: 0 done (or a dry run), 1 an upload failed or a file could not be confirmed (nothing was
pruned), 2 usage error.
EOF
}

die() { echo "bucket-sync: $*" >&2; exit "${2:-2}"; }

cmd="${1:-}"
case "$cmd" in
  version | --version)
    echo "bucket-sync $FEATURE_VERSION"
    exit 0 ;;
  push) shift ;;
  -h | --help | help | "") usage; [ -n "$cmd" ] && exit 0; exit 2 ;;
  *) usage >&2; die "unknown command '$cmd'" ;;
esac

dry=0
prune=1
retention="$RETENTION_DEFAULT"
args=()
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry=1 ;;
    --no-prune) prune=0 ;;
    --retention-days)
      [ $# -ge 2 ] || die "--retention-days needs a number"
      retention="$2"; shift ;;
    --retention-days=*) retention="${1#*=}" ;;
    -h | --help) usage; exit 0 ;;
    --) shift; args+=("$@"); break ;;
    -*) die "unknown option '$1'" ;;
    *) args+=("$1") ;;
  esac
  shift
done
[ "${#args[@]}" -eq 2 ] || { usage >&2; die "push takes a folder and a remote path"; }
src="${args[0]}"
dest="${args[1]}"

[[ "$retention" =~ ^[0-9]+$ ]] || die "retention '$retention' is not a whole number of days"
command -v rclone >/dev/null 2>&1 || die "rclone is not installed" 1
[ -d "$src" ] || die "folder '$src' does not exist"
src="$(cd "$src" && pwd -P)"
[ -n "$dest" ] || die "the remote path is empty"
# A remote path with no "name:" is a folder; refuse one that holds, or sits in, the source, where
# the copy would feed itself.
if [[ "$dest" != *:* || "$dest" == /* || "$dest" == ./* || "$dest" == ../* ]]; then
  d="$(realpath -m -- "$dest")"
  case "$d/" in "$src/"* ) die "the destination '$dest' is inside the folder being pushed" ;; esac
  case "$src/" in "$d/"* ) die "the destination '$dest' contains the folder being pushed" ;; esac
fi

# --immutable: a file that exists on the remote with other content fails instead of being replaced.
# --retries 3 covers a flaky link. rclone's stdout carries only data here; its notices go to stderr.
common=(--retries 3 --low-level-retries 5 --log-level NOTICE)
copy_flags=(--immutable)
[ "$dry" -eq 1 ] && copy_flags+=(--dry-run)

rc=0
echo "bucket-sync: pushing '$src' to the remote$([ "$dry" -eq 1 ] && echo ' (dry run)')"
rclone copy "${common[@]}" "${copy_flags[@]}" -- "$src" "$dest" || rc=1

# Confirm every local file against the remote. --one-way ignores remote files we do not hold;
# --combined - writes "= path" for a match, "- path" missing remotely, "* path" different and
# "! path" unreadable, to stdout.
confirmed=""
check_rc=0
confirmed="$(rclone check "${common[@]}" --one-way --combined - -- "$src" "$dest")" || check_rc=$?
if [ "$check_rc" -ne 0 ] && [ "$dry" -eq 0 ]; then rc=1; fi

declare -A ok=()
n_ok=0
while IFS= read -r line; do
  [ "${line:0:2}" = "= " ] && { ok["${line:2}"]=1; n_ok=$((n_ok + 1)); }
done <<< "$confirmed"

n_local="$(find "$src" -type f | wc -l)"
echo "bucket-sync: $n_ok of $n_local local file(s) confirmed on the remote"

if [ "$dry" -eq 0 ] && [ "$rc" -ne 0 ]; then
  echo "bucket-sync: FAILED: an upload failed or a file is not confirmed; nothing was pruned" >&2
  exit 1
fi

if [ "$prune" -eq 0 ]; then
  echo "bucket-sync: --no-prune: nothing pruned"
  [ "$dry" -eq 1 ] && exit 0
  exit "$rc"
fi

age=()
[ "$retention" -gt 0 ] && age=(-mmin "+$((retention * 1440))")
pruned=0
kept=0
pending=0
while IFS= read -r -d '' f; do
  rel="${f#"$src"/}"
  if [ "${ok[$rel]+x}" = x ]; then
    if [ "$dry" -eq 1 ]; then
      echo "bucket-sync: would prune $rel"
      pruned=$((pruned + 1))
    elif rm -f -- "$f"; then
      pruned=$((pruned + 1))
    else
      echo "bucket-sync: could not remove $rel" >&2
      rc=1
    fi
  else
    pending=$((pending + 1))
    [ "$dry" -eq 1 ] && echo "bucket-sync: would upload $rel first (old enough to prune, not on the remote yet)"
  fi
done < <(find "$src" -type f "${age[@]}" -print0)
kept=$((n_local - pruned))

verb="pruned"
[ "$dry" -eq 1 ] && verb="would prune"
echo "bucket-sync: $verb $pruned file(s) older than $retention day(s); kept $kept"
[ "$pending" -gt 0 ] && [ "$dry" -eq 1 ] && echo "bucket-sync: $pending old file(s) are not on the remote yet"
exit "$rc"
