#!/usr/bin/env bash
# Installs the bucket-sync Feature: rclone (pinned and checksum-verified, only when absent), the
# bucket-sync command and the Feature Taskfile. Feature options arrive as upper-cased environment
# variables (see devcontainer-feature.json): RETENTIONDAYS, RCLONEVERSION.
#
# rclone: downloaded from the publisher (downloads.rclone.org) as the release zip, verified against
# the sha256 pinned in rclone-checksums.txt for that version and architecture or, for a version not
# listed there, against the release's SHA256SUMS; never piped into a shell. Kept as it is when the
# image already has one.
set -euo pipefail

# shellcheck source=src/bucket-sync/dcf-curl.sh
. "$(cd "$(dirname "$0")" && pwd)/dcf-curl.sh"

DOWNLOADS=https://downloads.rclone.org
RETENTIONDAYS="${RETENTIONDAYS:-30}"
RCLONEVERSION="${RCLONEVERSION:-1.75.2}"

if [ "$(id -u)" -ne 0 ]; then
  echo "bucket-sync: install.sh must run as root (the devcontainer Feature lifecycle does this)." >&2
  exit 1
fi
if [[ ! "$RETENTIONDAYS" =~ ^[0-9]+$ ]]; then
  echo "bucket-sync: option retentionDays '$RETENTIONDAYS' is not a whole number of days." >&2
  exit 1
fi

feature_dir="$(cd "$(dirname "$0")" && pwd)"
version="$(sed -n 's/^[[:space:]]*"version":[[:space:]]*"\([^"]*\)".*/\1/p' "$feature_dir/devcontainer-feature.json" | head -n 1)"

# sed reads all of rclone's output: `| head -n 1` would close the pipe early and, under pipefail,
# fail the install on SIGPIPE.
rclone_version_line() { "$1" version 2>/dev/null | sed -n 1p; }

install_rclone() {
  local arch v asset sum tmp missing=()
  command -v curl >/dev/null 2>&1 || missing+=(curl ca-certificates)
  command -v unzip >/dev/null 2>&1 || missing+=(unzip)
  if [ "${#missing[@]}" -gt 0 ]; then
    if command -v apt-get >/dev/null 2>&1; then
      apt-get update -qq
      apt-get install -y -qq --no-install-recommends "${missing[@]}"
      rm -rf /var/lib/apt/lists/*
    else
      echo "bucket-sync: missing ${missing[*]} and no apt-get to install them." >&2
      return 1
    fi
  fi
  case "$(uname -m)" in
    x86_64 | amd64) arch=amd64 ;;
    aarch64 | arm64) arch=arm64 ;;
    *) echo "bucket-sync: rclone: unsupported architecture $(uname -m) (amd64 and arm64)" >&2; return 1 ;;
  esac

  v="$RCLONEVERSION"
  if [ "$v" = latest ]; then
    v="$(dcf_curl -fsSL "$DOWNLOADS/version.txt" | sed -n 's/^rclone v\{0,1\}\([0-9][0-9.]*\).*/\1/p' | head -n 1)"
    echo "bucket-sync: rcloneVersion latest resolves to $v"
  fi
  v="${v#v}"
  if [[ ! "$v" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "bucket-sync: could not resolve an rclone version from '$RCLONEVERSION'" >&2
    return 1
  fi

  asset="rclone-v${v}-linux-${arch}.zip"
  tmp="$(mktemp -d)"
  # shellcheck disable=SC2064  # expand now: the trap must remove this tmp
  trap "rm -rf '$tmp'" RETURN
  # 1. The digest pinned in this Feature: no trust in what the server says about itself.
  sum="$(awk -v n="$asset" '$2 == n { print $1; exit }' "$feature_dir/rclone-checksums.txt" 2>/dev/null || true)"
  if [ -z "$sum" ]; then
    # 2. A version not pinned here: the release's SHA256SUMS from the publisher.
    sum="$(dcf_curl -fsSL "$DOWNLOADS/v${v}/SHA256SUMS" | awk -v n="$asset" '$2 == n { print $1; exit }' || true)"
    [ -n "$sum" ] && echo "bucket-sync: rclone $v is not pinned in this Feature; verifying against the release's SHA256SUMS"
  fi
  if [[ ! "$sum" =~ ^[0-9a-f]{64}$ ]]; then
    echo "bucket-sync: no sha256 for $asset (not in rclone-checksums.txt, not in the release's SHA256SUMS)." >&2
    return 1
  fi
  echo "bucket-sync: downloading rclone v${v} (${asset})..."
  dcf_curl -fsSL -o "$tmp/$asset" "$DOWNLOADS/v${v}/$asset"
  echo "${sum}  $tmp/$asset" | sha256sum -c -
  unzip -q -j -o "$tmp/$asset" "rclone-v${v}-linux-${arch}/rclone" -d "$tmp/x"
  install -m 0755 "$tmp/x/rclone" /usr/local/bin/rclone
  rclone_version_line /usr/local/bin/rclone
}

if found="$(command -v rclone 2>/dev/null)"; then
  echo "bucket-sync: keeping the rclone already in the image ($found, $(rclone_version_line "$found")); rcloneVersion '$RCLONEVERSION' is ignored."
else
  install_rclone
fi

# ------------------------------------------------------------ the command ----
share=/usr/local/share/bucket-sync-feature
mkdir -p "$share"
{
  echo "# Written by the bucket-sync Feature's install.sh from its options; sourced by bucket-sync."
  printf 'RETENTIONDAYS=%q\n' "$RETENTIONDAYS"
  printf 'FEATURE_VERSION=%q\n' "${version:-unknown}"
} > "$share/options.env"
chmod 0644 "$share/options.env"
install -m 0755 "$feature_dir/bucket-sync.sh" /usr/local/bin/bucket-sync
printf '%s\n' "${version:-unknown}" > "$share/version"
chmod 0644 "$share/version"

# ---------------------------------------------------- Feature Taskfile ----
# Drop this Feature's taskfile.yml where the go-task Feature's registry picks
# it up (namespace = Feature id), and refresh the registry if go-task is
# already installed; otherwise go-task refreshes it when it installs. See
# the go-task Feature README for the one-line root Taskfile include.
if [ "${INSTALLTASKFILE:-true}" = "true" ]; then
  includes_d=/usr/local/share/go-task/includes.d
  mkdir -p "$includes_d"
  install -m 0644 "$(cd "$(dirname "$0")" && pwd)/taskfile.yml" "$includes_d/bucket-sync.yml"
  if command -v task-features-registry >/dev/null 2>&1; then task-features-registry; fi
fi
