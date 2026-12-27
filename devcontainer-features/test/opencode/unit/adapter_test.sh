#!/usr/bin/env bash
# Docker-free tests of the opencode Feature's agent-adapter-opencode, with a fake `opencode` that
# records every call with its folder, arguments, OPENCODE_CONFIG_CONTENT and stdin. No model, no
# network. What OpenCode itself does with them was checked by hand on 1.19.6 and 2.6.7 (NOTES.md).
# Part of `task lint` (`task test:opencode-unit`). ADAPTER_SH points the test at another copy.
# shellcheck disable=SC2016  # fake programs are written with single-quoted scripts on purpose
set -u

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
adapter_sh="${ADAPTER_SH:-$root/src/opencode/agent-adapter-opencode.sh}"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
T="$(cd "$T" && pwd -P)"

pass=0 fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); echo "ok   - $1"; else fail=$((fail + 1)); echo "FAIL - $1 (expected '$2', got '$3')"; fi; }
contains() { case "$2" in *"$3"*) pass=$((pass + 1)); echo "ok   - $1" ;; *) fail=$((fail + 1)); echo "FAIL - $1 (no '$3' in '$2')" ;; esac; }
lacks() { case "$2" in *"$3"*) fail=$((fail + 1)); echo "FAIL - $1 ('$3' found in '$2')" ;; *) pass=$((pass + 1)); echo "ok   - $1" ;; esac; }

bin="$T/bin"; mkdir -p "$bin" "$T/repo" "$T/other" "$T/home"
cp "$adapter_sh" "$bin/agent-adapter-opencode"; chmod +x "$bin/agent-adapter-opencode"
cat > "$bin/opencode" <<'FAKE'
#!/usr/bin/env bash
case "$*" in
  --version) echo "${FAKE_VERSION:-1.19.6}"; exit 0 ;;
  "debug config") echo "${FAKE_CONFIG:-{\}}"; exit 0 ;;
  "session list --format json") echo "${FAKE_SESSIONS:-[]}"; exit 0 ;;
esac
echo "$(pwd -P)|$*" >> "$FAKE_CALLS"
printf '%s' "${OPENCODE_CONFIG_CONTENT:-}" > "$FAKE_CONTENT"
[ "$1" != run ] || cat > "$FAKE_STDIN"
exit 0
FAKE
chmod +x "$bin/opencode"
export PATH="$bin:$PATH" HOME="$T/home" FAKE_CALLS="$T/calls" FAKE_CONTENT="$T/content" FAKE_STDIN="$T/stdin"
unset XDG_CONFIG_HOME OPENCODE_CONFIG_CONTENT AGENT_MODEL AGENT_SESSION_NAME AGENT_ADAPTER_OPENCODE_AUTO \
  COMPONENT_REGISTRY_SKILLS COMPONENT_REGISTRY_SKILLS_MODE COMPONENT_REGISTRY_FORGET
A=agent-adapter-opencode
calls() { cat "$FAKE_CALLS" 2>/dev/null; }
content() { cat "$FAKE_CONTENT" 2>/dev/null; }
reset() { : > "$FAKE_CALLS"; : > "$FAKE_CONTENT"; : > "$FAKE_STDIN"; }
run() { reset; out="$("$A" "$@" 2>&1 </dev/null)"; rc=$?; }

# ------------------------------------------------------------------ supports ----
sup="$($A supports)"
check "supports lists the working verbs" "new resume hint run-once skills skills-show supports" "$(printf '%s' "$sup" | tr '\n' ' ' | sed 's/ $//')"
bad=''
for v in start-bg wake attach list stop logs record trust mcp-attach session-busy session-stop session-remove; do
  run "$v" x "$T/repo"; [ "$rc" -eq 3 ] && [ -z "$(calls)" ] || bad="$bad $v($rc)"
done
check "every other verb exits 3 and starts nothing" "" "$bad"

# ---------------------------------------------------------------- new, resume ----
run new bob "$T/repo"
check "new: opencode in the folder" "$T/repo|" "$(calls)"
check "new: no settings of its own" "" "$(content)"
AGENT_MODEL=prov/m2 run new bob "$T/repo" -- --model old/one --agent build
check "new 1.x: the registry's model replaces --model" "$T/repo|--model prov/m2 --agent build" "$(calls)"
contains "new 1.x: the replacement said" "$out" "replaces --model old/one"
AGENT_MODEL=opus run new bob "$T/repo"
check "new: a model with no provider is left out" "$T/repo|" "$(calls)"
contains "new: and said" "$out" "provider/model"
FAKE_VERSION="opencode v2.6.7" AGENT_MODEL=prov/m2 run new bob "$T/repo" -- -m old/one
check "new 2.x: --standalone, no --model" "$T/repo|--standalone" "$(calls)"
check "new 2.x: the model in the config content" prov/m2 "$(content | jq -r .model)"
FAKE_SESSIONS="[{\"id\":\"ses_old\",\"title\":\"bob\",\"directory\":\"$T/repo\",\"updated\":1},{\"id\":\"ses_new\",\"title\":\"bob\",\"directory\":\"$T/repo\",\"updated\":2},{\"id\":\"ses_x\",\"title\":\"bob\",\"directory\":\"$T/other\",\"updated\":3}]" run resume bob "$T/repo"
check "resume: the folder's newest session of that title" "$T/repo|--session ses_new" "$(calls)"
run resume bob "$T/repo"
check "resume: none of that title, the last one" "$T/repo|--continue" "$(calls)"
contains "resume: and said" "$out" "no session of this folder is titled 'bob'"

# ------------------------------------------------------------------- run-once ----
reset; printf 'do the thing' | $A run-once bob "$T/repo" -- --agent build >/dev/null 2>&1
check "run-once: opencode run, the prompt not an argument" "$T/repo|run --agent build" "$(calls)"
check "run-once: the prompt on stdin" "do the thing" "$(cat "$FAKE_STDIN")"
reset; printf 'x' | AGENT_ADAPTER_OPENCODE_AUTO=1 AGENT_MODEL=prov/m2 $A run-once bob "$T/repo" >/dev/null 2>&1
check "run-once: --auto only when asked, the model left alone" "$T/repo|run --auto" "$(calls)"
run run-once bob "$T/repo"; check "run-once: an empty prompt refused" 2 "$rc"

# --------------------------------------------------------------------- skills ----
sk() { mkdir -p "$1/$2"; printf -- '---\nname: %s\ndescription: %s\n---\n' "$2" "$3" > "$1/$2/SKILL.md"; }
sk "$T/v1" common same; sk "$T/v1" mine one
sk "$T/v2" common same; sk "$T/v2" mine two
P="$HOME/.config/opencode/skills"
mkdir -p "$P/own-by-hand"
COMPONENT_REGISTRY_SKILLS="$T/v1" run skills bob "$T/repo"
check "skills: handed over" 0 "$rc"
lacks "skills: no --add-dir in what it says" "$out" "add-dir"
check "skills: one view, all personal" "common mine" "$(for d in common mine; do [ -d "$P/$d" ] && printf '%s ' "$d"; done | sed 's/ $//')"
COMPONENT_REGISTRY_SKILLS="$T/v2" run skills ann "$T/other"
check "skills: the shared one stays personal" yes "$([ -f "$P/common/SKILL.md" ] && echo yes || echo no)"
check "skills: the differing one leaves it" no "$([ -e "$P/mine" ] && echo yes || echo no)"
check "skills: a hand-made folder left" yes "$([ -d "$P/own-by-hand" ] && echo yes || echo no)"
own="$($A skills-show bob "$T/repo" | awk -F'\t' '$1 == "own" { print $2 }')"
check "skills: bob's own copy" yes "$(grep -q 'description: one' "$own/skills/mine/SKILL.md" && echo yes || echo no)"
run new bob "$T/repo"
check "start: the own folder in skills.paths" "$own/skills" "$(content | jq -r '.skills.paths[]')"
contains "start: said" "$out" "1 shared, 1 own"
FAKE_CONFIG='{"skills":{"paths":["/from/config"]}}' OPENCODE_CONFIG_CONTENT='{"username":"u","skills":{"paths":["/from/env"]}}' run new bob "$T/repo"
check "start 1.x: config and env paths kept" "/from/config /from/env $own/skills" "$(content | jq -r '.skills.paths | join(" ")')"
check "start: the rest of the env content kept" u "$(content | jq -r .username)"
OPENCODE_CONFIG_CONTENT='// jsonc' run new bob "$T/repo"
check "start: unreadable content left as it is" '// jsonc' "$(content)"
FAKE_VERSION=2.6.7 run new bob "$T/repo"
check "start 2.x: --standalone" "$T/repo|--standalone" "$(calls)"
reset; printf 'x' | $A run-once bob "$T/repo" >/dev/null 2>&1
check "run-once: the own folder too" "$own/skills" "$(content | jq -r '.skills.paths[]')"
XDG_CONFIG_HOME="$T/xdg" COMPONENT_REGISTRY_SKILLS="$T/v1" run skills bob "$T/repo"
check "skills: XDG_CONFIG_HOME is followed" yes "$([ -f "$T/xdg/opencode/skills/mine/SKILL.md" ] && echo yes || echo no)"
COMPONENT_REGISTRY_FORGET=1 run skills bob "$T/repo"
check "forget: the own folder gone" no "$([ -e "$own" ] && echo yes || echo no)"
run new bob "$T/repo"
check "forget: a start passes nothing" "" "$(content)"

echo "opencode adapter unit: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
