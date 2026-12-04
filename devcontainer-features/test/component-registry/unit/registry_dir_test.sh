#!/usr/bin/env bash
# Docker-free tests of the component-registry Feature's layer list folders (2.5.0, ADR-0099): the
# drop-in folder registry.d beside the layer list (*.yml and *.yaml, byte order, later is higher,
# no dotfiles or subfolders, an empty drop-in), registryFile naming a folder (the whole list, no
# registry.d), drop-ins without the main file, neither (the error names both), a layer id used twice
# across files (refused, both files named), errors and explain naming the file a layer came from,
# version and layer-list listing every file, COMPONENT_REGISTRY_DIRS (absolute and relative, after
# the repository's lists, from .env), and a drop-in added or removed taking effect at the next
# resolve. Part of `task lint` (`task test:component-registry-unit`).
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
unset COMPONENT_REGISTRY_WHOAMI COMPONENT_REGISTRY_FILE COMPONENT_REGISTRY_DIRS \
  COMPONENT_REGISTRY_WHOAMI_TASK_VAR COMPONENT_REGISTRY_FILE_TASK_VAR COMPONENT_REGISTRY_DIRS_TASK_VAR
W=/Corp/team/me

new_case() {
  C="$T/case-$1"; mkdir -p "$C/repo/.devcontainer" "$C/layers"
  export COMPONENT_REGISTRY_STATE_DIR="$C/state"
  cd "$C/repo" || exit 1
}
# entry <id> <value>: one layer at /Corp of a path source whose skills/x sets v to <value>
entry() {
  mkdir -p "$C/layers/$1"; printf '[skills/x]\nv:value = %s\n' "$2" > "$C/layers/$1/l.layer"
  printf '  - id: %s\n    at: /Corp\n    sources:\n      - { kind: path, path: "%s" }\n' "$1" "$C/layers/$1"
}
# list <file> <id:value>...: a layer list file
list() { local f="$1" e; shift; mkdir -p "$(dirname "$f")"; echo "layers:" > "$f"; for e in "$@"; do entry "${e%%:*}" "${e#*:}" >> "$f"; done; }
v() { cat "$COMPONENT_REGISTRY_STATE_DIR/view/meta/skills/x/values/v" 2>/dev/null; }
R=.devcontainer/registry.yml D=.devcontainer/registry.d

# ------------------------------------------------- drop-ins: order and precedence ----
new_case order
list "$R" corp:corp
list "$D/90-personal.local.yml" mine:mine
list "$D/10-team.yaml" team:team
list "$D/.hidden.yml" hidden:hidden
list "$D/sub/deep.yml" deep:deep
list "$D/notes.txt" txt:txt
out="$(dcf-registry resolve --as "$W" 2>&1)"; rc=$?
check "drop-ins: resolve exits 0" 0 "$rc"
check "drop-ins: the last drop-in by name wins over the committed list" mine "$(v)"
contains "drop-ins: resolve names every file read" "$out" "layers in $R, $D/10-team.yaml, $D/90-personal.local.yml"
ex="$(dcf-registry explain skills/x)"
contains "drop-ins: explain lists the main file's layer first" "$ex" "1 corp at /Corp, source 1 (path): fetched"
contains "drop-ins: explain names the file a layer came from" "$ex" "2 team at /Corp, source 1 (path): fetched"
contains "drop-ins: explain names the drop-in and line" "$ex" "listed in $D/90-personal.local.yml:2"
contains "drop-ins: explain names the main file" "$ex" "listed in $R:2"
for id in hidden deep txt; do lacks "drop-ins: $id is not read" "$ex" " $id at "; done
list "$D/50-higher.yml" corp-top:top
rm "$D/90-personal.local.yml"
dcf-registry resolve --as "$W" >/dev/null 2>&1
check "drop-ins: byte order of names (10 < 50)" top "$(v)"
printf 'layers:\n' > "$D/B.yml"; entry upper upper >> "$D/B.yml"
printf 'layers:\n' > "$D/a.yml"; entry lower lower >> "$D/a.yml"
dcf-registry resolve --as "$W" >/dev/null 2>&1
check "drop-ins: byte order, not locale order (B < a)" lower "$(v)"
rm "$D/B.yml" "$D/a.yml"

# version and layer-list list every file
out="$(dcf-registry version)"
contains "version: the drop-in folder" "$out" "drop-ins: $C/repo/$D/*.yml, *.yaml"
contains "version: the files read, lowest first" "$out" "$(printf 'files read, lowest first:\n  %s\n  %s\n  %s' "$R" "$D/10-team.yaml" "$D/50-higher.yml")"
out="$(dcf-registry layer-list)"; rc=$?
check "layer-list: every file, one per line" "$(printf '%s\n' "$C/repo/$R" "$C/repo/$D/10-team.yaml" "$C/repo/$D/50-higher.yml")" "$out"
check "layer-list: exit 0" 0 "$rc"

# an empty drop-in and layers: [] are fine; the main file keeps its rule
: > "$D/20-empty.yml"; printf '# nothing yet\n' > "$D/21-comment.yml"; printf 'layers: []\n' > "$D/22-none.yml"
dcf-registry resolve --as "$W" >/dev/null 2>&1; check "an empty drop-in is fine" 0 $?
cp "$R" "$C/keep.yml"; : > "$R"
out="$(dcf-registry resolve --as "$W" 2>&1)"; rc=$?
check "an empty main file is still refused" 2 "$rc"
contains "an empty main file: named" "$out" "$R:0: no layers: list in the file"
cp "$C/keep.yml" "$R"

# an error in a drop-in names its file and line
printf 'layers:\n  - id: bad\n    at: /Corp\n    colour: red\n' > "$D/30-bad.yml"
out="$(dcf-registry resolve --as "$W" 2>&1)"; rc=$?
check "a bad drop-in: exit 2" 2 "$rc"
contains "a bad drop-in: its file and line" "$out" "$D/30-bad.yml:4: unknown key 'colour'"
printf 'layers:\n  - id: bad\n    at: Corp\n    sources:\n      - { kind: path, path: x }\n' > "$D/30-bad.yml"
out="$(dcf-registry resolve --as "$W" 2>&1)"
contains "a bad layer in a drop-in: its file and line" "$out" "$D/30-bad.yml:2: layer 3: at 'Corp' must be an absolute path"
rm "$D/30-bad.yml"

# a layer id used twice across files
list "$D/40-dup.yml" team:again
out="$(dcf-registry resolve --as "$W" 2>&1)"; rc=$?
check "a duplicate id across files: exit 2" 2 "$rc"
contains "a duplicate id: names both files" "$out" "$D/40-dup.yml:2: layer 3: id 'team' is already used by layer 2 ($D/10-team.yaml:2)"
rm "$D/40-dup.yml"

# ------------------------------------- a drop-in added or removed takes effect ----
new_case change
list "$R" corp:corp
dcf-registry resolve --as "$W" >/dev/null 2>&1
check "change: the committed list alone" corp "$(v)"
list "$D/90-me.local.yml" me:me
out="$(dcf-registry resolve --as "$W" 2>&1)"
contains "change: an added drop-in's layer is fetched" "$out" "layer me source 1 (path): fetched"
check "change: an added drop-in is resolved" me "$(v)"
rm "$D/90-me.local.yml"
dcf-registry resolve --as "$W" >/dev/null 2>&1
check "change: a removed drop-in is gone from the view" corp "$(v)"
check "change: its layer copy is removed" no "$([ -e "$COMPONENT_REGISTRY_STATE_DIR/copies/me" ] && echo yes || echo no)"

# ----------------------------------------- registryFile is a folder; no main file ----
new_case folder
list config/lists/20-b.yml b:b
list config/lists/10-a.yml a:a
list config/registry.d/90-x.yml x:x
list "$D/90-y.yml" y:y
export COMPONENT_REGISTRY_FILE=config/lists
out="$(dcf-registry resolve --as "$W" 2>&1)"; rc=$?
check "a folder as the list: exit 0" 0 "$rc"
check "a folder as the list: its files in name order" b "$(v)"
contains "a folder as the list: files named" "$out" "layers in config/lists/10-a.yml, config/lists/20-b.yml"
lacks "a folder as the list: no registry.d read" "$(dcf-registry explain skills/x)" " y at "
contains "version: a folder" "$(dcf-registry version)" "layer list: $C/repo/config/lists (from COMPONENT_REGISTRY_FILE in the environment), a folder"
rm config/lists/*.yml
out="$(dcf-registry resolve --as "$W" 2>&1)"; rc=$?
check "an empty folder as the list: exit 2" 2 "$rc"
contains "an empty folder as the list: said" "$out" "no layer list in the folder $C/repo/config/lists"
unset COMPONENT_REGISTRY_FILE

out="$(dcf-registry resolve --as "$W" 2>&1)"; rc=$?
check "drop-ins without the main file: exit 0" 0 "$rc"
check "drop-ins without the main file: resolved" y "$(v)"
contains "version: the main file not there yet" "$(dcf-registry version)" "layer list: $C/repo/$R (from the default (COMPONENT_REGISTRY_FILE is not set)), not there yet"
rm -r "$D"
out="$(dcf-registry resolve --as "$W" 2>&1)"; rc=$?
check "neither: exit 2" 2 "$rc"
contains "neither: names both places" "$out" "no layer list at $C/repo/$R (from the default (COMPONENT_REGISTRY_FILE is not set)) and no *.yml or *.yaml file in $C/repo/$D"
out="$(dcf-registry layer-list)"; rc=$?
check "neither: layer-list exit 1" 1 "$rc"
check "neither: layer-list prints the registryFile's path" "$C/repo/$R" "$out"

# ------------------------------------------------------ COMPONENT_REGISTRY_DIRS ----
new_case dirs
list "$R" corp:corp
list "$D/50-team.yml" team:team
list "$C/home/registry.d/10-me.yml" me:me
list personal/10-mine.yml mine:mine
export COMPONENT_REGISTRY_DIRS="$C/home/registry.d"
out="$(dcf-registry resolve --as "$W" 2>&1)"
check "DIRS: read after the repository's lists, whatever the names" me "$(v)"
contains "DIRS: explain names the file" "$(dcf-registry explain skills/x)" "listed in $C/home/registry.d/10-me.yml:2"
export COMPONENT_REGISTRY_DIRS="$C/home/registry.d:$C/missing::personal"
out="$(dcf-registry resolve --as "$W" 2>&1)"; rc=$?
check "DIRS: a missing folder and an empty entry are skipped" 0 "$rc"
check "DIRS: a relative folder is the repository's, read in the given order" mine "$(v)"
out="$(dcf-registry version)"
contains "version: each folder of DIRS" "$out" "more lists: $C/missing/*.yml, *.yaml (from COMPONENT_REGISTRY_DIRS in the environment), no such folder"
contains "version: the files of DIRS" "$out" "  personal/10-mine.yml"
unset COMPONENT_REGISTRY_DIRS
printf 'COMPONENT_REGISTRY_DIRS=%s\n' "$C/home/registry.d" > .env
dcf-registry resolve --as "$W" >/dev/null 2>&1
check "DIRS: from .env" me "$(v)"
rm .env; rm -f "$R"; rm -r "$D"
printf 'COMPONENT_REGISTRY_DIRS=%s\n' "$C/home/registry.d" > .devcontainer/.env
dcf-registry resolve --as "$W" >/dev/null 2>&1; rc=$?
check "DIRS alone (no list in the repository): resolved" "0 me" "$rc $(v)"

echo "component-registry dir unit: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
