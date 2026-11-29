#!/usr/bin/env bash
set -euo pipefail

prepare_facilitator_state() {
    local state="$1" default="$2" target
    if [ "$state" = "$default" ] && ! mountpoint -q "$state" && [ ! -L "$state" ]; then
        target="$HOME/.local/state/devcontainer-features/facilitator"
        mkdir -p "$target"
        chmod 700 "$target"
        sudo -n mkdir -p "$(dirname "$state")"
        if [ -e "$state" ]; then
            if [ ! -d "$state" ] || ! sudo -n rmdir "$state"; then
                echo "facilitator-state: $state is not an empty directory; preserve and migrate it before retrying" >&2
                return 1
            fi
        fi
        sudo -n ln -s "$target" "$state"
    fi

}

configure_facilitator_state() {
    local state="$1" default="$2"
    prepare_facilitator_state "$state" "$default"
    facilitator-setup
    if [ ! -w "$state" ] || [ ! -s "$state/anchors" ]; then
        echo "facilitator-state: setup did not initialize writable state at $state" >&2
        return 1
    fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    state="${FACILITATOR_HOME:?FACILITATOR_HOME must be set}"
    case "${1:-setup}" in
        prepare) prepare_facilitator_state "$state" /var/lib/devcontainer-features/facilitator ;;
        setup) configure_facilitator_state "$state" /var/lib/devcontainer-features/facilitator ;;
        *) echo "usage: facilitator-state.sh [prepare|setup]" >&2; exit 2 ;;
    esac
fi
