#!/usr/bin/env bash
# open-model-agent-setup: post-create hook and `task open-model-agent:check`. Runs as the remote user.
# Reports what the agent will use: config file, endpoint, model, whether the key variable is set (never
# its value) and whether the endpoint answers. Changes nothing and is never fatal.
# The Feature's volume and the links into it (also done at every start).
command -v open-model-agent-local >/dev/null 2>&1 && open-model-agent-local persist
conf="${OPENCODE_CONFIG:-/usr/local/share/open-model-agent/opencode.json}"

if [ ! -r "$conf" ]; then
  echo "open-model-agent: no config at $conf (is OPENCODE_CONFIG overridden?)"
  exit 0
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "open-model-agent: config $conf (jq missing, not inspected)"
  exit 0
fi

provider="$(jq -r '.provider // {} | keys[0] // empty' "$conf")"
endpoint="$(jq -r --arg p "$provider" '.provider[$p].options.baseURL // empty' "$conf")"
model="$(jq -r '.model // empty' "$conf")"
small="$(jq -r '.small_model // empty' "$conf")"
keyref="$(jq -r --arg p "$provider" '.provider[$p].options.apiKey // empty' "$conf")"
only="$(jq -r '.enabled_providers // [] | join(",")' "$conf")"

# The key is only ever tested for presence, and sent to the endpoint's /models; never printed.
keyval=""
case "$keyref" in
  "")
    key="no key configured"
    ;;
  "{file:"*"}")
    keyfile="${keyref#\{file:}"
    keyfile="${keyfile%\}}"
    case "$keyfile" in \~/*) keyfile="$HOME/${keyfile#\~/}" ;; esac
    if [ -s "$keyfile" ] && [ -r "$keyfile" ]; then
      key="key file $keyfile is present"
      keyval="$(tr -d '\r\n' <"$keyfile")"
    else
      key="key file $keyfile is missing or empty"
    fi
    ;;
  "{env:"*"}")
    keyenv="${keyref#\{env:}"
    keyenv="${keyenv%\}}"
    if [ -n "${!keyenv:-}" ]; then
      key="$keyenv is set"
      keyval="${!keyenv}"
    else
      key="$keyenv is not set (fine for a server that needs no key)"
    fi
    ;;
  *)
    key="key is written into the config (not recommended)"
    ;;
esac

reach="unknown"
if [ -n "$endpoint" ] && command -v curl >/dev/null 2>&1; then
  # The header goes in on stdin (-H @-), so the key is never on a command line.
  code="$(printf '%s\n' "${keyval:+Authorization: Bearer $keyval}" | curl -sS -o /dev/null -m 4 -w '%{http_code}' -H @- "${endpoint%/}/models" 2>/dev/null || true)" # dcf-curl: allow a one-shot reachability probe, not a download
  case "$code" in
    2*) reach="answers (HTTP $code)" ;;
    401 | 403) reach="answers but refuses the key (HTTP $code)" ;;
    000 | "") reach="not reachable from this container" ;;
    *) reach="answers HTTP $code" ;;
  esac
fi

echo "open-model-agent: config $conf; provider ${provider:-none}${only:+ (only $only enabled)}; endpoint ${endpoint:-none} ($reach); model ${model:-none}${small:+, small model $small}; $key"
exit 0
