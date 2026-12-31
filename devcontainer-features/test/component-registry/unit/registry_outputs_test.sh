#!/usr/bin/env bash
# Docker-free tests of the component-registry Feature's text file outputs (2.6.0, ADR-0100): a file
# merged from the layers that apply, lowest first, under "## Layer <id>" (none with heading: false,
# the output's or the layer's), a layers: filter (filter only, layer order stays), namespaced and
# not-applying layers left out, text checks (NUL, invalid UTF-8, the 256 KiB cap, a symlink),
# refused targets (.., an absolute path, a variable not allowed or unset, a hidden folder), the
# ownership rules (a person's own file never replaced, an owned file updated, an edited one left, a
# same-bytes file adopted, removal when no layer gives the file or the output is gone), a drop-in
# holding only outputs, no writing for another path (--as), and explain outputs. Part of
# `task lint` (`task test:component-registry-unit`).
# shellcheck disable=SC2016,SC2088  # the targets are literal registry.yml text, expanded by dcf-registry
set -u

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
src="$root/src/component-registry"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
T="$(cd "$T" && pwd -P)"

pass=0 fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); echo "ok   - $1"; else fail=$((fail + 1)); echo "FAIL - $1 (expected '$2', got '$3')"; fi; }
contains() { case "$2" in *"$3"*) pass=$((pass + 1)); echo "ok   - $1" ;; *) fail=$((fail + 1)); echo "FAIL - $1 (no '$3' in '$2')" ;; esac; }
lacks() { case "$2" in *"$3"*) fail=$((fail + 1)); echo "FAIL - $1 ('$3' found in '$2')" ;; *) pass=$((pass + 1)); echo "ok   - $1" ;; esac; }

bin="$T/bin"; mkdir -p "$bin"
for f in dcf-registry registry-source-path; do cp "$src/$f.sh" "$bin/$f"; chmod +x "$bin/$f"; done
export PATH="$bin:$PATH" COMPONENT_REGISTRY_SHARE_DIR="$T/share"
unset COMPONENT_REGISTRY_FILE COMPONENT_REGISTRY_DIRS COMPONENT_REGISTRY_WHOAMI_TASK_VAR \
  COMPONENT_REGISTRY_FILE_TASK_VAR COMPONENT_REGISTRY_DIRS_TASK_VAR XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME
export COMPONENT_REGISTRY_WHOAMI=/Corp/team/me

new_case() {
  C="$T/case-$1"; mkdir -p "$C/repo/.devcontainer" "$C/layers" "$C/home"
  export COMPONENT_REGISTRY_STATE_DIR="$C/state" HOME="$C/home" COPILOT_HOME="$C/home/copilot" CLAUDE_CONFIG_DIR="$C/home/claude"
  cd "$C/repo" || exit 1
}
# layer <id> <at> [extra key lines]: a layer entry of a path source $C/layers/<id>
layer() {
  mkdir -p "$C/layers/$1"
  printf '  - id: %s\n    at: %s\n%s    sources:\n      - { kind: path, path: "%s" }\n' "$1" "$2" "${3:-}" "$C/layers/$1"
}
give() { mkdir -p "$(dirname "$C/layers/$1/$2")"; printf '%s\n' "$3" > "$C/layers/$1/$2"; }
R=.devcontainer/registry.yml D=.devcontainer/registry.d
CP() { cat "$COPILOT_HOME/copilot-instructions.md" 2>/dev/null; }
resolve() { out="$(dcf-registry resolve "$@" 2>&1)"; rc=$?; }

# ------------------------------------------------------- merge, order and headings ----
new_case merge
{
  echo "layers:"
  layer corp /Corp
  layer other /Other
  layer team /Corp/team "    heading: false\n"
  layer ns /Corp "    namespace: acme\n"
  layer me /Corp/team/me
  echo "outputs:"
  printf '  - file: AGENTS.md\n    to: $COPILOT_HOME/copilot-instructions.md\n'
  printf '  - file: docs/AGENTS.md\n    to: ~/notes/plain.md\n    heading: false\n'
  printf '  - file: AGENTS.md\n    to: ${CLAUDE_CONFIG_DIR}/rules/registry.md\n    layers: [me, ns, corp]\n'
} > "$R"
sed -i 's/\\n/\n/g' "$R"
give corp AGENTS.md "corp rules"
give other AGENTS.md "other rules"
give team AGENTS.md "team rules"
give ns AGENTS.md "ns rules"
printf 'me rules\n\n\n' > "$C/layers/me/AGENTS.md"
give corp docs/AGENTS.md "corp doc"
give me docs/AGENTS.md "me doc"
resolve
check "merge: resolve exits 0" 0 "$rc"
check "merge: lowest first, a heading per layer, none for heading: false, not-applying and namespaced left out" \
  "$(printf '## Layer corp\n\ncorp rules\n\nteam rules\n\n## Layer me\n\nme rules')" "$(CP)"
check "merge: heading: false on the output" "$(printf 'corp doc\n\nme doc')" "$(cat "$HOME/notes/plain.md")"
check "merge: layers filters (namespaced named), layer order stays" \
  "$(printf '## Layer corp\n\ncorp rules\n\n## Layer ns\n\nns rules\n\n## Layer me\n\nme rules')" "$(cat "$CLAUDE_CONFIG_DIR/rules/registry.md")"
check "merge: owner-only file" 600 "$(stat -c %a "$COPILOT_HOME/copilot-instructions.md")"
contains "merge: resolve says what it wrote" "$out" "output AGENTS.md: written $COPILOT_HOME/copilot-instructions.md (from corp team me)"
ex="$(dcf-registry explain outputs)"
contains "explain: the output and target" "$ex" "AGENTS.md -> \$COPILOT_HOME/copilot-instructions.md"
contains "explain: the state" "$ex" "written: from corp team me"
contains "explain: a not-applying layer" "$ex" "not-applying  other@"
contains "explain: a namespaced layer" "$ex" "namespaced    ns@"
contains "explain: a layer not listed" "$ex" "not-listed    team@"
contains "explain: the list line" "$ex" "$R:"
contains "explain: who writes" "$ex" "written by a resolve for /Corp/team/me"

# a second resolve: unchanged; a layer edit updates the owned file
resolve
contains "rerun: unchanged" "$(dcf-registry explain outputs)" "unchanged: already holds the merged text"
give me AGENTS.md "me rules v2"
resolve
contains "update: an owned file follows the layers" "$(CP)" "me rules v2"
contains "update: said" "$out" "output AGENTS.md: updated"

# the person edits it: left, and stays left
echo "my own line" >> "$COPILOT_HOME/copilot-instructions.md"
give me AGENTS.md "me rules v3"
resolve
contains "edited: left as it is" "$(CP)" "my own line"
lacks "edited: not updated" "$(CP)" "v3"
contains "edited: said" "$out" "was edited since the registry wrote it"
# removing it makes it the registry's again
rm "$COPILOT_HOME/copilot-instructions.md"
resolve
contains "edited, removed: written again" "$(CP)" "me rules v3"

# no layer gives the file: the owned, unchanged file is removed
rm "$C"/layers/*/docs/AGENTS.md
resolve
check "removal: an owned file no layer gives is removed" no "$([ -e "$HOME/notes/plain.md" ] && echo yes || echo no)"
contains "removal: said" "$(dcf-registry explain outputs)" "removed: no layer gives docs/AGENTS.md any more"

# an output gone from the list: its unchanged file is removed
grep -v 'CLAUDE_CONFIG_DIR\|layers: \[me' "$R" | sed '$d' > "$R.new" && mv "$R.new" "$R"
resolve
check "orphan: the file of an output gone is removed" no "$([ -e "$CLAUDE_CONFIG_DIR/rules/registry.md" ] && echo yes || echo no)"

# another path (--as): nothing written
give me AGENTS.md "me rules v4"
resolve --as /Corp/team
lacks "--as another path: the home file is not touched" "$(CP)" "v4"
contains "--as another path: explain says why" "$(dcf-registry explain outputs --as /Corp/team)" "not-written: outputs are written by a resolve for /Corp/team/me"

# ------------------------------------------------------------- a person's own file ----
new_case foreign
{ echo "layers:"; layer corp /Corp; printf 'outputs:\n  - file: AGENTS.md\n    to: $COPILOT_HOME/copilot-instructions.md\n    heading: false\n'; } > "$R"
give corp AGENTS.md "corp rules"
mkdir -p "$COPILOT_HOME"; echo "mine" > "$COPILOT_HOME/copilot-instructions.md"
resolve
check "foreign: never replaced" mine "$(CP)"
contains "foreign: said" "$out" "the registry did not write it"
rm "$C/layers/corp/AGENTS.md"; resolve
check "foreign: not removed when no layer gives the file" mine "$(CP)"
give corp AGENTS.md "corp rules"; echo "corp rules" > "$COPILOT_HOME/copilot-instructions.md"
resolve
contains "same bytes: adopted" "$(dcf-registry explain outputs)" "the registry takes it as its own"
give corp AGENTS.md "corp rules v2"; resolve
check "adopted: then updated" "corp rules v2" "$(CP)"
rm "$COPILOT_HOME/copilot-instructions.md"; ln -s /dev/null "$COPILOT_HOME/copilot-instructions.md"
resolve
check "symlink target: left" yes "$([ -L "$COPILOT_HOME/copilot-instructions.md" ] && echo yes)"

# ------------------------------------------------------------------- text checks ----
new_case text
{ echo "layers:"; for l in a b c d e; do layer "$l" /; done; printf 'outputs:\n  - file: AGENTS.md\n    to: ~/out/AGENTS.md\n'; } > "$R"
give a AGENTS.md "good a"
printf 'bad\000nul\n' > "$C/layers/b/AGENTS.md"
printf 'bad \xff\xfe utf\n' > "$C/layers/c/AGENTS.md"
head -c 300000 /dev/zero | tr '\0' 'x' > "$C/layers/d/AGENTS.md"
echo "secret" > "$C/secret"; ln -s "$C/secret" "$C/layers/e/AGENTS.md"
resolve
check "text: resolve exits 0" 0 "$rc"
check "text: only the text file is merged" "$(printf '## Layer a\n\ngood a')" "$(cat "$HOME/out/AGENTS.md")"
ex="$(dcf-registry explain outputs)"
contains "text: NUL skipped" "$ex" "holds a NUL byte"
contains "text: invalid UTF-8 skipped" "$ex" "not valid UTF-8"
contains "text: size cap" "$ex" "larger than 256 KiB"
contains "text: symlink skipped" "$ex" "a symlink is not read"
contains "text: said at resolve" "$out" "skipped the file of layer b"

# --------------------------------------------- OpenCode's folder, XDG_CONFIG_HOME unset ----
new_case xdg
{
  echo "layers:"; layer a /
  echo "outputs:"
  printf '  - file: AGENTS.md\n    to: $XDG_CONFIG_HOME/opencode/AGENTS.md\n    heading: false\n'
  printf '  - file: AGENTS.md\n    to: $XDG_CONFIG_HOME/git/config\n'
} > "$R"
give a AGENTS.md "for opencode"
resolve
check "xdg: unset, OpenCode's AGENTS.md goes below ~/.config" "for opencode" "$(cat "$HOME/.config/opencode/AGENTS.md" 2>/dev/null)"
contains "xdg: unset, no other folder below ~/.config" "$(dcf-registry explain outputs)" "\$XDG_CONFIG_HOME is not set"
check "xdg: nothing else written there" no "$([ -e "$HOME/.config/git/config" ] && echo yes || echo no)"
XDG_CONFIG_HOME="$C/home/cfg" resolve
check "xdg: set, it is used" "for opencode" "$(cat "$C/home/cfg/opencode/AGENTS.md" 2>/dev/null)"

# ------------------------------------------------------------------- refused targets ----
new_case paths
{
  echo "layers:"; layer a /
  echo "outputs:"
  for t in '~/../escape.md' '/etc/dcf-test.md' '$PATH/x.md' '$COMPONENT_REGISTRY_OUTPUT_NOPE/x.md' '~/.ssh/authorized_keys' 'x.md' '$HOME/a/../b.md' '~/ok.md' '$HOME/ok.md'; do
    printf '  - file: AGENTS.md\n    to: %s\n' "$t"
  done
  printf '  - file: ../AGENTS.md\n    to: ~/up.md\n'
} > "$R"
give a AGENTS.md "a"
resolve
check "paths: resolve exits 0 (never fatal)" 0 "$rc"
ex="$(dcf-registry explain outputs)"
contains "paths: .. refused" "$ex" "'..' is refused"
contains "paths: absolute refused" "$ex" "to '/etc/dcf-test.md' must start with ~/ or \$NAME/"
contains "paths: a variable not allowed" "$ex" "\$PATH is not a root an output may use"
contains "paths: unset variable" "$ex" "\$COMPONENT_REGISTRY_OUTPUT_NOPE is not set"
contains "paths: hidden folder refused" "$ex" "'.ssh' is refused"
contains "paths: a relative target refused" "$ex" "to 'x.md' must start"
contains "paths: file with .. refused" "$ex" "file '../AGENTS.md' is not a relative path"
contains "paths: a second output to one file skipped" "$ex" "is already written by output"
check "paths: nothing escaped" "no no" "$([ -e "$C/escape.md" ] && echo yes || echo no) $([ -e /etc/dcf-test.md ] && echo yes || echo no)"
check "paths: the good one written" a "$(sed 1,2d "$HOME/ok.md")"
export COMPONENT_REGISTRY_OUTPUT_NOPE="$C/home/nope"
resolve
check "paths: the variable set, written" a "$(sed 1,2d "$C/home/nope/x.md")"
unset COMPONENT_REGISTRY_OUTPUT_NOPE
resolve
check "paths: the variable unset again, the file is kept" a "$(sed 1,2d "$C/home/nope/x.md")"

# --------------------------------------------------------------------- the parser ----
new_case parser
{ echo "layers:"; layer a /; } > "$R"
give a AGENTS.md "from a"
mkdir -p "$D"
printf 'outputs:\n  - file: AGENTS.md\n    to: ~/x.md\n' > "$D/10-out.yml"
resolve
check "drop-in: a file holding only outputs" "$(printf '## Layer a\n\nfrom a')" "$(cat "$HOME/x.md")"
contains "drop-in: explain names it" "$(dcf-registry explain outputs)" "$D/10-out.yml:2"
printf 'outputs:\n  - file: AGENTS.md\n    to: ~/x.md\n    mode: 644\n' > "$D/10-out.yml"
resolve
check "parser: an unknown output key is fatal" 2 "$rc"
contains "parser: the key and line named" "$out" "unknown key 'mode' in an output"
printf 'outputs:\n  - file: AGENTS.md\n    to: ~/x.md\n    layers: [nobody]\n' > "$D/10-out.yml"
resolve
contains "parser: an unknown layer id is said" "$out" "layers names nobody, which is no layer of the list"

echo "component-registry outputs unit: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
