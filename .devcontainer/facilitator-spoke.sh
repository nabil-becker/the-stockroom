#!/usr/bin/env bash
# This workspace as a spoke of the Primary Facilitator hub (trust domain
# cluster.local), exposing only its main agent beyond this container.
#   seed <node-id> <handle>   postCreate: write mesh.yml when there is none
#   start <handle>            postStart: infrastructure up, the handle registered
# Never fatal: a broken Facilitator must not stop the workspace starting.
# Joining is separate: the Engineer runs `facilitator node invite` on the hub,
# then `facilitator node join --token <file>` here and `facilitator infra down`
# then `up`.
set -uo pipefail

warn() { printf 'facilitator-spoke: %s\n' "$*" >&2; }

mesh_file() { printf '%s' "${FACILITATOR_MESH_FILE:-.devcontainer/mesh.yml}"; }

seed_mesh() {
    local node="$1" handle="$2" file
    file="$(mesh_file)"
    if [ -e "$file" ]; then
        # `node join` writes the hub into this file: never replace it. From
        # facilitator 0.9.4 `node join` refuses a mesh.yml with no policies:
        # block; a missing block already meant the starter, so naming it is
        # the only change made to an existing file.
        if ! grep -qE '^policies:' "$file"; then
            sed -i '1i policies: starter' "$file" ||
                warn "could not add policies: starter to $file"
        fi
        grep -qE '^role:[[:space:]]*spoke[[:space:]]*$' "$file" ||
            warn "$file exists and is not role: spoke; left as is"
        grep -qE "^[[:space:]]+\"?${handle}\"?:[[:space:]]*private[[:space:]]*$" "$file" ||
            warn "$file does not expose $handle at private; left as is"
        return 0
    fi
    mkdir -p "$(dirname "$file")" || return 1
    (umask 077 && cat > "$file") <<EOF
preset: team
policies: starter
role: spoke
node:
  id: $node
trust:
  cluster.local: private
expose:
  "*": local
  $handle: private
EOF
}

start_spoke() {
    local handle="$1"
    facilitator infra up || warn "facilitator infra up failed; see facilitator infra status"
    facilitator register "$handle" >/dev/null ||
        warn "facilitator register $handle failed; agents start it unattached"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    case "${1:-}" in
        seed) [ $# -eq 3 ] || { warn "usage: $0 seed <node-id> <handle>"; exit 2; }
            seed_mesh "$2" "$3" || warn "could not write $(mesh_file)" ;;
        start) [ $# -eq 2 ] || { warn "usage: $0 start <handle>"; exit 2; }
            start_spoke "$2" ;;
        *) warn "usage: $0 seed <node-id> <handle> | start <handle>"; exit 2 ;;
    esac
    exit 0
fi
