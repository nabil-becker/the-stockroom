#!/usr/bin/env bash
# Makes OpenCode a member of this collection's ecosystem: agent-adapter-opencode (the participant
# component's adapter, which also takes the component registry's skills), the participants option and
# the Feature Taskfile. It installs no opencode binary and downloads nothing from the publisher: the
# image, the repository or another Feature does that. Feature options arrive as upper-cased
# environment variables: PARTICIPANTS, INSTALLTASKFILE.
set -euo pipefail

PARTICIPANTS="${PARTICIPANTS:-false}"

if [ "$(id -u)" -ne 0 ]; then
  echo "opencode: install.sh must run as root (the devcontainer Feature lifecycle does this)." >&2
  exit 1
fi
case "$PARTICIPANTS" in
  true | false) ;;
  *)
    echo "opencode: invalid participants option '$PARTICIPANTS' (true or false)" >&2
    exit 1
    ;;
esac

# the adapter reads and writes OPENCODE_CONFIG_CONTENT and the session list with jq
if ! command -v jq >/dev/null 2>&1; then
  if command -v apt-get >/dev/null 2>&1; then
    apt-get update -qq
    apt-get install -y -qq --no-install-recommends jq
    rm -rf /var/lib/apt/lists/*
  else
    echo "opencode: WARNING - jq not found and no apt-get to install it; agents' own skills and models are not passed." >&2
  fi
fi
command -v opencode >/dev/null 2>&1 || echo "opencode: opencode is not on PATH at build; this Feature installs no binary, so install it in the image or a later step." >&2

feature_dir="$(cd "$(dirname "$0")" && pwd)"
install -m 0755 "$feature_dir/agent-adapter-opencode.sh" /usr/local/bin/agent-adapter-opencode

if [ "$PARTICIPANTS" = "true" ]; then
  bash "$feature_dir/participant/install-participant.sh" --by opencode --taskfile "${INSTALLTASKFILE:-true}"
fi

# ---------------------------------------------------- Feature Taskfile ----
# Drop this Feature's taskfile.yml where the go-task Feature's registry picks
# it up (namespace = Feature id), and refresh the registry if go-task is
# already installed; otherwise go-task refreshes it when it installs. See
# the go-task Feature README for the one-line root Taskfile include.
if [ "${INSTALLTASKFILE:-true}" = "true" ]; then
  includes_d=/usr/local/share/go-task/includes.d
  mkdir -p "$includes_d"
  install -m 0644 "$feature_dir/taskfile.yml" "$includes_d/opencode.yml"
  if command -v task-features-registry >/dev/null 2>&1; then task-features-registry; fi
fi
