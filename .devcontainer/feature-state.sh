#!/usr/bin/env bash
# Stopgap for Envbuilder/Coder, which omits Feature mounts: link
# /var/lib/devcontainer-features/<name> to persistent state in $HOME.
# Never fails; each problem is reported on one line and skipped.
set -u

FEATURE_STATE_ROOT="${FEATURE_STATE_ROOT:-/var/lib/devcontainer-features}"
FEATURE_STATE_NAMES=(gh git claude-code component-registry openbao sign-packet)

link_feature_state() {
    local name="$1" state="$FEATURE_STATE_ROOT/$1" target="$HOME/.local/state/devcontainer-features/$1"
    if [ -L "$state" ] || mountpoint -q "$state" 2>/dev/null; then
        return 0
    fi
    if [ -e "$state" ] && { [ ! -d "$state" ] || [ -n "$(ls -A "$state" 2>/dev/null)" ]; }; then
        echo "feature-state: $state is not empty; preserve and migrate it before retrying" >&2
        return 0
    fi
    if ! { mkdir -p "$target" && chmod 700 "$target"; }; then
        echo "feature-state: cannot create $target" >&2
        return 0
    fi
    if ! sudo -n mkdir -p "$FEATURE_STATE_ROOT" 2>/dev/null; then
        echo "feature-state: sudo unavailable; $name state not linked" >&2
        return 0
    fi
    if [ -d "$state" ]; then
        sudo -n rmdir "$state" 2>/dev/null || { echo "feature-state: cannot replace $state" >&2; return 0; }
    fi
    sudo -n ln -s "$target" "$state" 2>/dev/null || echo "feature-state: cannot link $state" >&2
    return 0
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    for name in "${@:-${FEATURE_STATE_NAMES[@]}}"; do
        link_feature_state "$name"
    done
fi
exit 0
