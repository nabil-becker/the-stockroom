#!/usr/bin/env bash
# Docker-free test of the state-folder helper src/common/dcf-persist.sh and its home fallback
# (ADR-0098): a fake findmnt reads a mount table file and a fake sudo always refuses, so nothing
# here needs a mount or privilege. A Feature folder that is missing or an empty folder of the image
# becomes a link to the home state folder (mode 700) and reports (home, writable); idempotent; a
# folder with content moved into an empty home folder, left alone when both have content; a mount,
# a folder outside the state root, a link made elsewhere and DCF_PERSIST_FALLBACK=0 untouched; no
# fallback when the home is on the image; XDG_STATE_HOME honoured; a dangling link's folder made
# again; a parent that needs root without sudo reported (skipped as root). Always exit 0. Part of
# `task lint` (`task test:common-unit`). DCF_PERSIST_SH points the test at another copy.
# shellcheck disable=SC2016  # check bodies are evaluated later, on purpose
set -u
exec </dev/null

here="$(cd "$(dirname "$0")" && pwd)"
helper="${DCF_PERSIST_SH:-$here/../../../src/common/dcf-persist.sh}"

T="$(mktemp -d)"
trap 'chmod -R u+w "$T" 2>/dev/null; rm -rf "$T"' EXIT

pass=0 fail=0 skip=0
ok() { pass=$((pass + 1)); echo "ok   - $1"; }
bad() { fail=$((fail + 1)); echo "FAIL - $1${2:+ ($2)}"; }
check() { if eval "$2"; then ok "$1"; else bad "$1" "$2"; fi; }
has() { case "$3" in *"$2"*) ok "$1" ;; *) bad "$1" "no '$2' in: $3" ;; esac; }
hasnt() { case "$3" in *"$2"*) bad "$1" "unexpected '$2' in: $3" ;; *) ok "$1" ;; esac; }

mkdir -p "$T/bin" "$T/root" "$T/home"
# findmnt -no SOURCE|FSTYPE|TARGET --target <path>: the longest entry of $MOUNTS that holds it.
cat >"$T/bin/findmnt" <<'F'
#!/usr/bin/env bash
field="${2:-}" p="$(readlink -m "${4:-/}")" best="" line=""
while read -r tgt fs src; do
  case "$p/" in "$tgt"/* | "$tgt/") [ "${#tgt}" -ge "${#best}" ] && { best="$tgt"; line="$tgt $fs $src"; } ;; esac
done <"$MOUNTS"
[ -n "$line" ] || line="/ overlay overlay"
set -- $line
case "$field" in TARGET) echo "$1" ;; FSTYPE) echo "$2" ;; SOURCE) echo "$3" ;; esac
F
printf '#!/bin/sh\nexit 1\n' >"$T/bin/sudo"
printf '#!/bin/sh\nexit 1\n' >"$T/bin/mountpoint"
chmod +x "$T/bin/"*
export MOUNTS="$T/mounts"
printf '/ overlay overlay\n%s ext4 /dev/sdb\n' "$T/home" >"$MOUNTS"

run() { # [VAR=value ...] -- <dcf-persist args>: stdout and stderr, then the exit code
  local envs=()
  while [ "$1" != -- ]; do envs+=("$1"); shift; done
  shift
  env -u XDG_STATE_HOME -u DCF_PERSIST_FALLBACK PATH="$T/bin:$PATH" HOME="$T/home" DCF_STATE_ROOT="$T/root" \
    "${envs[@]}" bash "$helper" "$@" 2>&1
  echo "exit=$?"
}
H="$T/home/.local/state/devcontainer-features"

# A missing Feature folder: linked to the home, 700, reported as home.
out="$(run -- --label gh "$T/root/gh")"
check "missing: the Feature folder is a link" '[ -L "$T/root/gh" ] && [ "$(readlink "$T/root/gh")" = "$H/gh" ]'
check "missing: the home folder is mode 700" '[ "$(stat -c %a "$H/gh")" = 700 ]'
has "missing: says it linked" "gh: $T/root/gh now links to $H/gh" "$out"
has "missing: reported as home and writable" "gh: $T/root/gh (home, writable)" "$out"
has "always exit 0" "exit=0" "$out"

out="$(run -- --label gh "$T/root/gh")"
hasnt "idempotent: no second link" "now links" "$out"
has "idempotent: still home" "(home, writable)" "$out"

# An empty folder of the image.
mkdir "$T/root/git"
out="$(run -- "$T/root/git/")"
check "empty image folder: replaced by a link" '[ -L "$T/root/git" ] && [ -d "$H/git" ]'
has "empty image folder: label from the name" "git: $T/root/git (home, writable)" "$out"

# A folder of the image with content, the home folder missing: moved.
mkdir -p "$T/root/az/sub" && echo token >"$T/root/az/sub/f"
out="$(run -- "$T/root/az")"
check "content: moved into the home folder" '[ -L "$T/root/az" ] && [ "$(cat "$H/az/sub/f")" = token ]'
has "content: says it moved" "its content moved there" "$out"

# Both have content: nothing changed.
mkdir -p "$T/root/argocd" "$H/argocd" && echo image >"$T/root/argocd/a" && echo home >"$H/argocd/b"
out="$(run -- "$T/root/argocd")"
check "conflict: the image folder stays" '[ ! -L "$T/root/argocd" ] && [ -f "$T/root/argocd/a" ] && [ -f "$H/argocd/b" ] && [ ! -e "$H/argocd/a" ]'
has "conflict: reported" "both have content; nothing changed" "$out"
has "conflict: backing still image" "argocd: $T/root/argocd (image, writable)" "$out"

# A mount (a named volume) is never touched.
mkdir -p "$T/root/claude-code" && echo x >"$T/root/claude-code/f"
echo "$T/root/claude-code ext4 /var/lib/docker/volumes/cc/_data" >>"$MOUNTS"
out="$(run -- "$T/root/claude-code")"
check "mount: untouched" '[ ! -L "$T/root/claude-code" ] && [ -f "$T/root/claude-code/f" ] && [ ! -e "$H/claude-code" ]'
has "mount: reported as volume" "(volume, writable)" "$out"

# The opt-out, a folder outside the state root, a home on the image.
out="$(run DCF_PERSIST_FALLBACK=0 -- "$T/root/copilot")"
check "opt-out: a plain folder" '[ -d "$T/root/copilot" ] && [ ! -L "$T/root/copilot" ] && [ ! -e "$H/copilot" ]'
has "opt-out: reported as image" "(image, writable)" "$out"
out="$(run -- "$T/elsewhere/kube-state")"
check "outside the state root: a plain folder" '[ -d "$T/elsewhere/kube-state" ] && [ ! -L "$T/elsewhere/kube-state" ] && [ ! -e "$H/kube-state" ]'
mkdir -p "$T/imagehome"
out="$(run HOME="$T/imagehome" -- "$T/root/coder-cli")"
check "home on the image: no link" '[ ! -L "$T/root/coder-cli" ] && [ ! -e "$T/imagehome/.local" ]'

# XDG_STATE_HOME wins over HOME.
out="$(run XDG_STATE_HOME="$T/home/xdg" -- "$T/root/openbao")"
check "XDG_STATE_HOME: link into it" '[ "$(readlink "$T/root/openbao")" = "$T/home/xdg/devcontainer-features/openbao" ]'
has "XDG_STATE_HOME: home" "(home, writable)" "$out"

# A link made elsewhere (copilot-home's ~/.copilot) is left alone; a dangling own link is mended.
mkdir -p "$T/home/.copilot" && ln -s "$T/home/.copilot" "$T/root/cp2"
out="$(run -- "$T/root/cp2")"
check "foreign link: kept" '[ "$(readlink "$T/root/cp2")" = "$T/home/.copilot" ] && [ ! -e "$H/cp2" ]'
has "foreign link: backing of its target" "(bind, writable)" "$out"
rm -rf "$H/gh"
out="$(run -- "$T/root/gh")"
check "dangling link: its folder made again, 700" '[ -d "$H/gh" ] && [ "$(stat -c %a "$H/gh")" = 700 ]'
has "dangling link: home" "(home, writable)" "$out"

# The state root needs root and there is no passwordless sudo.
if [ "$(id -u)" -eq 0 ]; then
  skip=$((skip + 1)); echo "skip - no-root case (running as root)"
else
  mkdir -p "$T/locked/root" && chmod 555 "$T/locked/root"
  out="$(run DCF_STATE_ROOT="$T/locked/root" -- "$T/locked/root/sign-packet")"
  has "no sudo: reported" "needs root to link it" "$out"
  has "no sudo: still exit 0" "exit=0" "$out"
  check "no sudo: nothing linked" '[ ! -e "$T/locked/root/sign-packet" ]'
fi

echo "dcf-persist: $pass passed, $fail failed, $skip skipped"
[ "$fail" -eq 0 ]
