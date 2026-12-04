#!/usr/bin/env bash
# dcf-persist: make a tool's state directory usable by the current user and
# say where it lives. The one helper behind every <id>-setup post-create hook
# of this collection (claude-code, git, gh, az), so they all behave the same:
#
#   dcf-persist [--label <name>] <dir>...
#
# For each <dir>: create it (with sudo when the parent is not writable), hand
# it to the current user when its top level is owned by someone else (named
# volumes and bind mounts arrive owned by root or by the host's uid), and
# print one line: label, path, what backs it, and whether it is writable.
# Backing is one of
#   volume  a named volume: survives rebuilds, deleted by a container-engine
#           storage reset or a move to another engine;
#   bind    a folder from the host disk: survives all of that;
#   home    a link into the user's state folder (below): survives restarts
#           and rebuilds while the home folder's volume lives;
#   image   the container filesystem: gone at the next rebuild.
#
# Home fallback (ADR-0098). A Feature's own state directory, a direct child of
# /var/lib/devcontainer-features (DCF_STATE_ROOT), that no mount backs, because
# the engine ignored the Feature's `mounts` (Envbuilder, so Coder), becomes a
# link to ${XDG_STATE_HOME:-$HOME/.local/state}/devcontainer-features/<name>
# (mode 700, the invoking user's HOME), made with sudo -n when needed. Only
# when that home folder is itself not on the container filesystem. A mount is
# never touched. A folder of the image with content is moved into an empty or
# missing home folder (copied, then removed); when both have content nothing
# is changed and it is reported. DCF_PERSIST_FALLBACK=0 turns this off.
#
# Never fatal (exit 0 always): a problem is reported, and the rest of
# post-create goes on. Canonical copy: src/common/dcf-persist.sh; the other
# Features carry a verbatim copy, checked by `task lint`.
set -u

label=""
if [ "${1:-}" = "--label" ]; then label="$2"; shift 2; fi
[ $# -gt 0 ] || { echo "usage: dcf-persist [--label <name>] <dir>..." >&2; exit 0; }

me="$(id -u):$(id -g)"
can_root() { [ "$(id -u)" -eq 0 ] || { command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; }; }
as_root() { # run a command as root: directly, or through passwordless sudo
  if [ "$(id -u)" -eq 0 ]; then "$@"; elif command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then sudo -n "$@"; else return 1; fi
}

backing_of() { # <path> -> volume | bind | image, of the nearest folder that exists
  local p="$1" src fstype
  while [ ! -e "$p" ] && [ "$p" != / ] && [ "$p" != . ]; do p="$(dirname "$p")"; done
  src="$(findmnt -no SOURCE --target "$p" 2>/dev/null || true)"
  fstype="$(findmnt -no FSTYPE --target "$p" 2>/dev/null || true)"
  # The container's own filesystem is the overlay root. A named volume shows
  # the engine's volume store as its source (/var/lib/docker/volumes/<name>/
  # _data, or the podman equivalent); any other mount came from outside.
  case "$fstype" in overlay | "") echo image ;; *) case "$src" in *"/volumes/"*) echo volume ;; *) echo bind ;; esac ;; esac
}

is_mount() { # <dir>: a mount point; any of three checks saying so is enough
  [ -d "$1" ] && [ ! -L "$1" ] || return 1
  if command -v mountpoint >/dev/null 2>&1 && mountpoint -q "$1" 2>/dev/null; then return 0; fi
  if [ "$(findmnt -no TARGET --target "$1" 2>/dev/null | head -n 1)" = "$1" ]; then return 0; fi
  [ "$(stat -c %d "$1" 2>/dev/null)" != "$(stat -c %d "$(dirname "$1")" 2>/dev/null)" ]
}

empty_dir() { [ -d "$1" ] && [ -z "$(ls -A "$1" 2>/dev/null)" ]; }

state_root="${DCF_STATE_ROOT:-/var/lib/devcontainer-features}"
state_root="${state_root%/}"
home_base="" # where the home fallback keeps state, empty when it cannot be used
case "${XDG_STATE_HOME:-}" in
  /*) home_base="${XDG_STATE_HOME%/}/devcontainer-features" ;;
  *) case "${HOME:-}" in /?*) home_base="${HOME%/}/.local/state/devcontainer-features" ;; esac ;;
esac

wants_home() { # <dir>: the home fallback applies to it
  local dir="$1"
  [ "${DCF_PERSIST_FALLBACK:-1}" != 0 ] && [ -n "$home_base" ] || return 1
  [ "$(dirname "$dir")" = "$state_root" ] && [ ! -L "$dir" ] || return 1
  if [ -e "$dir" ]; then
    [ -d "$dir" ] && ! is_mount "$dir" && [ "$(backing_of "$dir")" = image ] || return 1
  fi
  # A home folder on the container filesystem would be lost just the same.
  [ "$(backing_of "$home_base")" != image ]
}

link_home() { # <dir> <name>: make <dir> a link to its home folder; 0 when it is one
  local dir="$1" name="$2" t parent moved=""
  t="$home_base/$(basename "$dir")"
  parent="$(dirname "$dir")"
  if ! { (umask 077 && mkdir -p "$t") 2>/dev/null && chmod 700 "$t" 2>/dev/null; }; then
    echo "$name: cannot create $t; $dir stays in the image" >&2; return 1
  fi
  [ -d "$parent" ] || mkdir -p "$parent" 2>/dev/null || as_root mkdir -p "$parent" 2>/dev/null || true
  if [ ! -w "$parent" ] && ! can_root; then
    echo "$name: $dir is in the image and $parent needs root to link it to $t (no passwordless sudo); state is lost at the next restart or rebuild" >&2; return 1
  fi
  if [ -d "$dir" ] && ! empty_dir "$dir"; then
    if ! empty_dir "$t"; then
      echo "$name: $dir (in the image) and $t both have content; nothing changed. Merge them into $t, remove $dir, then run dcf-persist again" >&2; return 1
    fi
    if ! { cp -a "$dir/." "$t/" 2>/dev/null || { as_root cp -a "$dir/." "$t/" 2>/dev/null && as_root chown -R "$me" "$t" 2>/dev/null; }; }; then
      find "$t" -mindepth 1 -delete 2>/dev/null || as_root find "$t" -mindepth 1 -delete 2>/dev/null || true
      echo "$name: could not copy $dir into $t; nothing changed" >&2; return 1
    fi
    chmod 700 "$t" 2>/dev/null || true
    moved=", its content moved there"
  fi
  if [ -e "$dir" ]; then
    # --one-file-system: never into a mount below it; its content is already in $t.
    if ! { rm -rf --one-file-system "$dir" 2>/dev/null || as_root rm -rf --one-file-system "$dir" 2>/dev/null; }; then
      echo "$name: could not remove $dir after copying it into $t; remove it and run dcf-persist again" >&2; return 1
    fi
  fi
  if ! { ln -s "$t" "$dir" 2>/dev/null || as_root ln -s "$t" "$dir" 2>/dev/null; }; then
    echo "$name: could not link $dir to $t" >&2; return 1
  fi
  echo "$name: $dir now links to $t (no mount here$moved)"
}

for dir in "$@"; do
  name="${label:-$(basename "$dir")}"
  [ "$dir" = / ] || dir="${dir%/}"
  if wants_home "$dir"; then link_home "$dir" "$name" || true; fi
  real="$dir"
  [ -L "$dir" ] && real="$(readlink -m "$dir")"
  if [ -L "$dir" ] && [ ! -e "$dir" ]; then (umask 077 && mkdir -p "$real") 2>/dev/null || true; fi
  if [ ! -d "$real" ]; then
    mkdir -p "$real" 2>/dev/null || as_root mkdir -p "$real" || { echo "$name: cannot create $dir" >&2; continue; }
  fi
  if [ "$(stat -L -c %u:%g "$dir" 2>/dev/null)" != "$me" ]; then
    # Only the top level is checked, so a large folder is not walked on every
    # start; -R because the contents came along with the same owner.
    as_root chown -R "$me" "$real" 2>/dev/null || true
  fi
  backing="$(backing_of "$real")"
  if [ -L "$dir" ] && [ -n "$home_base" ] && [ "$real" = "$(readlink -m "$home_base/$(basename "$dir")")" ] && [ "$backing" != image ]; then
    backing=home
  fi
  if [ -w "$dir" ]; then state=writable; else state="NOT writable by $(id -un)"; fi
  echo "$name: $dir ($backing, $state)"
  case "$backing" in
    volume) echo "$name: a named volume is deleted by a container-engine storage reset; for the host disk, bind-mount the same target in devcontainer.json (see the Feature README)." ;;
    home) echo "$name: no mount here (the engine ignored the Feature's mounts), so it links to $real in the home folder; it lasts as long as the home folder's volume." ;;
    image) echo "$name: inside the image, lost at the next rebuild; add the Feature's mount or set the directory variable to a mounted path." ;;
  esac
done
exit 0
