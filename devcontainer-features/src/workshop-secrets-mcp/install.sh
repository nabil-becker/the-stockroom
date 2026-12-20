#!/usr/bin/env bash
# The workshop-secrets-mcp Feature: the secrets MCP server and its own Python venv.
#   /opt/workshop-secrets-mcp/bin/python               venv with the pinned MCP SDK
#   /opt/workshop-secrets-mcp/workshop_secrets_mcp.py  the server
#   /opt/workshop-secrets-mcp/commands.rules           command rules (all commands allowed by default)
#   /opt/workshop-secrets-mcp/options.env              baoAddr and k8sRole, read by the server
#   /var/lib/devcontainer-features/workshop-secrets-mcp  state folder (audit log, optional AppRole files)
# Options arrive as upper-cased environment variables: BAOADDR, K8SROLE, MCPVERSION.
# The one download is `pip install mcp==<version>` from PyPI: an exact pin, not a hash check.
# DESTDIR (tests only) installs under another root, as a user, and skips the system steps;
# WORKSHOP_MCP_SKIP_VENV=1 (tests only) skips the venv.
set -euo pipefail

BAOADDR="${BAOADDR:-https://openbao.lab.thelizardslut.fans}"
K8SROLE="${K8SROLE:-coder-workspace}"
MCPVERSION="${MCPVERSION:-2.3.0}"
DESTDIR="${DESTDIR:-}"
feature_dir="$(cd "$(dirname "$0")" && pwd)"
app="$DESTDIR/opt/workshop-secrets-mcp"
state="$DESTDIR/var/lib/devcontainer-features/workshop-secrets-mcp"

if [ -z "$DESTDIR" ] && [ "$(id -u)" -ne 0 ]; then
  echo "workshop-secrets-mcp: install.sh must run as root (the devcontainer Feature lifecycle does this)." >&2
  exit 1
fi
if ! [[ "$MCPVERSION" =~ ^[0-9]+(\.[0-9]+){1,2}([a-z0-9.+-]*)$ ]]; then
  echo "workshop-secrets-mcp: mcpVersion '$MCPVERSION' is not a version number." >&2
  exit 1
fi
if ! [[ "$K8SROLE" =~ ^[A-Za-z0-9_.-]+$ ]]; then
  echo "workshop-secrets-mcp: k8sRole '$K8SROLE' may hold only letters, digits, '_', '.' and '-'." >&2
  exit 1
fi

if [ "${WORKSHOP_MCP_SKIP_VENV:-}" != "1" ]; then
  python=""
  for candidate in /usr/local/python/current/bin/python3 python3; do
    if command -v "$candidate" >/dev/null 2>&1; then
      python="$(command -v "$candidate")"
      break
    fi
  done
  if [ -z "$python" ]; then
    # Envbuilder ignores installsAfter and dependsOn, so the python Feature may not have
    # run yet: use the distro's python rather than depending on Feature order.
    if command -v apt-get >/dev/null 2>&1; then
      apt-get update -qq
      DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends python3 python3-venv
      rm -rf /var/lib/apt/lists/*
      python="$(command -v python3)"
    else
      echo "workshop-secrets-mcp: no python3 found and no apt-get to install one" >&2
      exit 1
    fi
  fi
  # A python3 installed earlier by another Feature may have no ensurepip (Debian/Ubuntu).
  if ! "$python" -c 'import ensurepip' >/dev/null 2>&1 && command -v apt-get >/dev/null 2>&1; then
    apt-get update -qq
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends python3-venv
    rm -rf /var/lib/apt/lists/*
  fi
  rm -rf "$app"
  mkdir -p "$app"
  "$python" -m venv "$app"
  "$app/bin/pip" install --quiet --disable-pip-version-check "mcp==${MCPVERSION}"
  "$app/bin/python" -c "import mcp.server.mcpserver"
else
  mkdir -p "$app"
fi

install -m 0644 "$feature_dir/workshop_secrets_mcp.py" "$app/workshop_secrets_mcp.py"
install -m 0644 "$feature_dir/commands.rules" "$app/commands.rules"
{
  echo "# Written by the workshop-secrets-mcp Feature's install.sh from its options; read by the server."
  printf 'BAO_ADDR=%q\n' "$BAOADDR"
  printf 'WORKSHOP_MCP_K8S_ROLE=%q\n' "$K8SROLE"
} > "$app/options.env"
chmod 0644 "$app/options.env"
[ -z "$DESTDIR" ] && chmod -R a+rX "$app"

# No volume (Envbuilder ignores mounts): a sticky, world-writable folder so whichever user runs
# the server can write its audit log (created 0600) and the operator can place AppRole files.
mkdir -p "$state"
chmod 1777 "$state"

echo "workshop-secrets-mcp: server installed in $app (mcp ${MCPVERSION}, OpenBao ${BAOADDR}, Kubernetes role ${K8SROLE})"

# ---------------------------------------------------- Feature Taskfile ----
if [ "${INSTALLTASKFILE:-true}" = "true" ]; then
  includes_d="$DESTDIR/usr/local/share/go-task/includes.d"
  mkdir -p "$includes_d"
  install -m 0644 "$(cd "$(dirname "$0")" && pwd)/taskfile.yml" "$includes_d/workshop-secrets-mcp.yml"
  if [ -z "$DESTDIR" ] && command -v task-features-registry >/dev/null 2>&1; then task-features-registry; fi
fi
