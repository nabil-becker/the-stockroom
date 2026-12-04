#!/usr/bin/env bash
# Docker-free, network-free tests of release 2.3.0 (ADR-0097): a source with format: skills reads
# Agent Skills folders (agentskills.io/specification) instead of *.layer files. A path source and a
# git source with path: each subfolder with a SKILL.md, or the copy root itself named after the
# source's path; the front matter checked (name 1-64 of a-z, 0-9 and -, no leading, trailing or
# double -, equal to the folder; description 1-1024 characters, not bytes; quoted, plain,
# multi-line and block values); a bad skill skipped with a warning and in problems.tsv while the
# others resolve; never namespaced; the layer list's checks (a bad format, db, plain http, a
# namespaced layer); the default format unchanged. Part of `task test:component-registry-unit`.
set -u

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
src="$root/src/component-registry"
command -v git >/dev/null || { echo "skip - git is needed"; exit 0; }

T="$(mktemp -d)"; T="$(cd "$T" && pwd -P)"
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); echo "ok   - $1"; else fail=$((fail + 1)); echo "FAIL - $1 (expected '$2', got '$3')"; fi; }
contains() { case "$2" in *"$3"*) pass=$((pass + 1)); echo "ok   - $1" ;; *) fail=$((fail + 1)); echo "FAIL - $1 (no '$3' in '$2')" ;; esac; }
lacks() { case "$2" in *"$3"*) fail=$((fail + 1)); echo "FAIL - $1 ('$3' found in '$2')" ;; *) pass=$((pass + 1)); echo "ok   - $1" ;; esac; }

export GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.email test@example.invalid; git config --global user.name test
git config --global init.defaultBranch main
bin="$T/bin"; mkdir -p "$bin" "$T/share"
for f in dcf-registry registry-source-path registry-source-git; do cp "$src/$f.sh" "$bin/$f"; chmod +x "$bin/$f"; done
export PATH="$bin:$PATH" COMPONENT_REGISTRY_SHARE_DIR="$T/share" COMPONENT_REGISTRY_BASE_DIR="$T/nobase"

skill() { # skill <folder> <front matter lines...>: a SKILL.md with that front matter and a body
  local d="$1"; shift; mkdir -p "$d"
  { printf -- '---\n'; printf '%s\n' "$@"; printf -- '---\n\n# Body of %s\n' "${d##*/}"; } > "$d/SKILL.md"
}
long() { local s='' i; for ((i = 0; i < $1; i++)); do s+="$2"; done; printf '%s' "$s"; }

# ------------------------------------------------------------- a folder of skills ----
S="$T/skills"
skill "$S/good-one" 'name: good-one' 'description: A plain description.' 'license: Apache-2.0'
mkdir -p "$S/good-one/scripts"; printf 'echo hi\n' > "$S/good-one/scripts/run.sh"
skill "$S/quoted" 'name: "quoted"' "description: \"Says \\\"hi\\\": with a colon\" # a comment"
skill "$S/single" "name: 'single'" "description: 'it''s fine'"
skill "$S/folded" 'name: folded' 'description: >-' '  over two' '  lines'
skill "$S/multi" 'name: multi' 'description: starts here' '  and goes on'
skill "$S/unicode" 'name: unicode' "description: $(long 1024 'é')"
skill "$S/wrong-name" 'name: other-name' 'description: x'
skill "$S/Upper" 'name: Upper' 'description: x'
skill "$S/double--hyphen" 'name: double--hyphen' 'description: x'
skill "$S/trailing-" 'name: trailing-' 'description: x'
skill "$S/no-desc" 'name: no-desc'
skill "$S/empty-desc" 'name: empty-desc' 'description: ""'
skill "$S/too-long" 'name: too-long' "description: $(long 1025 a)"
skill "$S/$(long 65 a)" "name: $(long 65 a)" 'description: x'
mkdir -p "$S/no-front"; printf '# no front matter\n' > "$S/no-front/SKILL.md"
mkdir -p "$S/open-front"; printf -- '---\nname: open-front\ndescription: x\n' > "$S/open-front/SKILL.md"
mkdir -p "$S/not-a-skill"; printf 'x\n' > "$S/not-a-skill/README.md"
printf '[skills/ignored]\nbody:text = a .layer file is not read in format: skills\n' > "$S/ignored.layer"

C="$T/case"; mkdir -p "$C/repo/.devcontainer"; cd "$C/repo" || exit 1
export COMPONENT_REGISTRY_STATE_DIR="$C/state"
list() { printf 'layers:\n%s' "$1" > .devcontainer/registry.yml; }
res() { out="$(dcf-registry resolve --as "${1:-/Corp/me}" 2>&1)"; rc=$?; echo "$out" >> "$T/resolve.log"; }
V="$C/state/view"
lsv() { find "$V/skills" -mindepth 1 -maxdepth 1 -printf '%f\n' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//'; }

list "  - id: mine
    at: /Corp
    sources:
      - { kind: path, path: \"$S\", format: skills }
"
res
check "format: skills: resolve succeeds with bad skills among good ones (exit 0)" 0 "$rc"
check "format: skills: exactly the valid skills, under their own names" "folded good-one multi quoted single unicode" "$(lsv)"
check "format: skills: SKILL.md copied as it is" "$(cat "$S/good-one/SKILL.md")" "$(cat "$V/skills/good-one/SKILL.md")"
check "format: skills: the skill's other files come with it" "echo hi" "$(cat "$V/skills/good-one/scripts/run.sh")"
check "format: skills: a .layer file in the source is not read" no "$([ -e "$V/skills/ignored" ] && echo yes || echo no)"
contains "a wrong name: skipped and said" "$out" "skipped skill wrong-name/SKILL.md: its name 'other-name' is not its folder name 'wrong-name'"
contains "upper case: skipped" "$out" "skipped skill Upper/SKILL.md: the folder name 'Upper' is no skill name"
contains "a double hyphen: skipped" "$out" "skipped skill double--hyphen/SKILL.md"
contains "a trailing hyphen: skipped" "$out" "skipped skill trailing-/SKILL.md"
contains "65 characters: skipped" "$out" "skipped skill $(long 65 a)/SKILL.md"
contains "no description: skipped" "$out" "skipped skill no-desc/SKILL.md: the front matter has no description"
contains "an empty description: skipped" "$out" "skipped skill empty-desc/SKILL.md: the front matter has no description"
contains "1025 characters: skipped" "$out" "skipped skill too-long/SKILL.md: its description is 1025 characters, more than 1024"
contains "no front matter: skipped" "$out" "skipped skill no-front/SKILL.md: SKILL.md does not start with a --- front matter"
contains "an unclosed front matter: skipped" "$out" "skipped skill open-front/SKILL.md: the SKILL.md front matter is not closed with ---"
contains "the warning points at the specification" "$out" "(agentskills.io/specification)"
lacks "a folder without SKILL.md is no skill and not said" "$out" "not-a-skill"
check "the skipped skills are in problems.tsv" 10 "$(grep -c 'not an Agent Skill' "$V/meta/problems.tsv")"
contains "explain names the source's SKILL.md" "$(dcf-registry explain skills/good-one --color never 2>&1)" "1:good-one/SKILL.md"
contains "the summary counts the skipped skills" "$out" "10 unreadable"

# ------------------------------------------------------------ at, order, no namespace ----
O="$T/own"; mkdir -p "$O/extra"; printf 'more\n' > "$O/extra/more.txt"
printf '[skills/good-one]\nfiles:value = @dir extra\n[skills/own]\nbody:text = own\n' > "$O/own.layer"
list "  - id: mine
    at: /Corp/team
    sources:
      - { kind: path, path: \"$S\", format: skills }
  - id: own
    at: /Corp
    sources:
      - { kind: path, path: \"$O\" }
"
res /Corp/me
check "a format: skills layer applies at its at only" "good-one own" "$(lsv)"
check "above its at, none of its files" "no" "$([ -f "$V/skills/good-one/SKILL.md" ] && echo yes || echo no)"
res /Corp/team/me
check "under its at: the skills and the other layer's" "folded good-one multi own quoted single unicode" "$(lsv)"
check "it merges with another layer's files of the same skill" "more" "$(cat "$V/skills/good-one/extra/more.txt" 2>/dev/null || cat "$V/skills/good-one/more.txt")"
check "and keeps its own" "echo hi" "$(cat "$V/skills/good-one/scripts/run.sh")"

# --------------------------------------------------------- the root is the skill ----
G="$T/repo-up"; mkdir -p "$G"
skill "$G/archify" 'name: archify' 'description: "Diagrams, quoted."'
mkdir -p "$G/archify/bin" "$G/archify/sub"; printf 'x\n' > "$G/archify/bin/archify.mjs"
skill "$G/archify/sub/inner" 'name: inner' 'description: part of archify, not a skill of its own'
skill "$G/archify-pr" 'name: archify-pr' 'description: another one'
printf 'top\n' > "$G/README.md"
git -C "$G" init -q && git -C "$G" add -A && git -C "$G" commit -qm one
c1="$(git -C "$G" rev-parse HEAD)"
list "  - id: archify
    at: /
    sources:
      - { kind: git, url: \"$G\", commit: $c1, path: archify, format: skills }
"
res /Corp/me
check "git path: the folder is the skill, named after the path" "archify" "$(lsv)"
check "git path: its files come with it" "x" "$(cat "$V/skills/archify/bin/archify.mjs")"
check "git path: a SKILL.md in a subfolder of a skill is part of it" "yes" "$([ -f "$V/skills/archify/sub/inner/SKILL.md" ] && echo yes)"
list "  - id: all
    at: /
    sources:
      - { kind: git, url: \"$G\", branch: main, format: skills }
"
res /Corp/me
check "git without path: each subfolder with a SKILL.md" "archify archify-pr" "$(lsv)"
mkdir -p "$T/rootskill"; skill "$T/rootskill" 'name: rootskill' 'description: x'
git -C "$T/rootskill" init -q && git -C "$T/rootskill" add -A && git -C "$T/rootskill" commit -qm one
list "  - id: r
    at: /
    sources:
      - { kind: git, url: \"$T/rootskill\", branch: main, format: skills }
"
res /Corp/me
check "a SKILL.md at the root without path: resolve goes on (exit 0)" 0 "$rc"
contains "a SKILL.md at the root without path: skipped and said" "$out" "it has no folder name (give the source a path"
list "  - id: r
    at: /
    sources:
      - { kind: path, path: \"$T/rootskill\", format: skills }
"
res /Corp/me
check "a path source pointing at a skill folder: the skill, named after the folder" "rootskill" "$(lsv)"

# ------------------------------------------------------------ the layer list's checks ----
list "  - id: a
    at: /
    sources:
      - { kind: path, path: \"$S\", format: zip }
"
res; check "a bad format refused (exit 2)" 2 "$rc"
contains "and says the two formats" "$out" "format is layer (the default: *.layer files) or skills"
list "  - id: a
    at: /
    sources:
      - { kind: db, driver: sqlite, path: x.db, table: t, format: skills }
"
res; check "format: skills on a db source refused (exit 2)" 2 "$rc"
list "  - id: a
    at: /
    sources:
      - { kind: http, url: \"https://example.invalid/a.layer\", format: skills }
"
res; check "format: skills on a plain http source refused (exit 2)" 2 "$rc"
contains "and says it needs archive" "$out" "needs archive"
list "  - id: a
    at: /
    namespace: acme
    sources:
      - { kind: path, path: \"$S\", format: skills }
"
res; check "format: skills in a namespaced layer refused (exit 2)" 2 "$rc"
contains "and says why" "$out" "cannot be in a layer with namespace acme"
L="$T/layerfmt"; mkdir -p "$L"; printf '[skills/plain]\nbody:text = plain\n' > "$L/p.layer"; skill "$L/s" 'name: s' 'description: x'
list "  - id: a
    at: /
    sources:
      - { kind: path, path: \"$L\", format: layer }
"
res /Corp/me
check "format: layer is the default reading (exit 0)" 0 "$rc"
check "format: layer reads *.layer files, not SKILL.md folders" "plain" "$(lsv)"

echo "component-registry skills: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
