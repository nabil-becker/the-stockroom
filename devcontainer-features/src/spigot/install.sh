#!/usr/bin/env bash
# The spigot Feature: gives register-engine the `spigot` register type.
#   /usr/local/lib/register-engine/types.d/spigot.py   the type (root-owned, 0644)
#   /usr/local/share/go-task/includes.d/spigot.yml     the Taskfile (installTaskfile)
# Keeps no state and downloads nothing. The types folder is created when register-engine has not
# been installed yet (Features of one build run in no promised order); register-engine leaves
# what is in it alone.
# DESTDIR (tests only) installs under another root, as a user, and skips the system steps.
set -euo pipefail

INSTALLTASKFILE="${INSTALLTASKFILE:-true}"
DESTDIR="${DESTDIR:-}"
feature_dir="$(cd "$(dirname "$0")" && pwd)"

if [ -z "$DESTDIR" ] && [ "$(id -u)" -ne 0 ]; then
  echo "spigot: install.sh must run as root (the devcontainer Feature lifecycle does this)." >&2
  exit 1
fi

types="$DESTDIR/usr/local/lib/register-engine/types.d"
if [ ! -d "$types" ]; then
  install -d -m 0755 "$(dirname "$types")" "$types"
fi
install -m 0644 "$feature_dir/types.d/spigot.py" "$types/spigot.py"
if [ -z "$DESTDIR" ]; then chown root:root "$types/spigot.py"; fi
echo "spigot: installed the spigot register type in $types"

# ---------------------------------------------------- Feature Taskfile ----
if [ "${INSTALLTASKFILE:-true}" = "true" ]; then
  includes_d="$DESTDIR/usr/local/share/go-task/includes.d"
  mkdir -p "$includes_d"
  install -m 0644 "$(cd "$(dirname "$0")" && pwd)/taskfile.yml" "$includes_d/spigot.yml"
  if [ -z "$DESTDIR" ] && command -v task-features-registry >/dev/null 2>&1; then task-features-registry; fi
fi
