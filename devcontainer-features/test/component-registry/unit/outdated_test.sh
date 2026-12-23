#!/usr/bin/env bash
# Docker-free tests of `dcf-registry outdated` and `update` (2.8.0) against a local git repository:
# the newest tag in the pinned major and overall, a commit pin, a branch behind, a tag that is not a
# version, the edit in flow and block form (quoted and bare), --dry-run, --major and a layer filter.
# Part of `task lint`.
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

bin="$T/bin"; mkdir -p "$bin" "$T/proj/.devcontainer"
for f in dcf-registry registry-source-git registry-source-path; do cp "$src/$f.sh" "$bin/$f"; chmod +x "$bin/$f"; done
export PATH="$bin:$PATH" COMPONENT_REGISTRY_STATE_DIR="$T/state" COMPONENT_REGISTRY_SHARE_DIR="$T/share"

g() { git -C "$T/r" -c user.email=t@t -c user.name=t "$@"; }
git init -q "$T/r"; g commit -q --allow-empty -m one
old="$(g rev-parse HEAD)"
for t in v1.0.0 v1.2.0 v1.10.0 v2.0.0 v2.1.0-rc1 stable; do g tag "$t"; done
g commit -q --allow-empty -m two
cat > "$T/proj/.devcontainer/registry.yml" <<YML
layers:
  - id: flow
    at: /
    sources:
      - { kind: git, url: "$T/r", tag: v1.0.0 }
  - id: block
    at: /
    sources:
      - kind: git
        url: $T/r
        tag: "v2.0.0"
  - id: sha
    at: /
    sources:
      - kind: git
        url: $T/r
        commit: ${old:0:7}
  - id: word
    at: /
    sources:
      - { kind: git, url: "$T/r", tag: stable }
  - id: follow
    at: /
    sources:
      - { kind: git, url: "$T/r", branch: master }
YML
cd "$T/proj" || exit 1
row() { dcf-registry outdated 2>&1 | awk -v l="$1" '$1 == l { print $4, $5, $6, $7 }'; }
check "tag: wanted stays in the major, latest crosses it" "v1.0.0 v1.10.0 v2.0.0 update" "$(row flow)"
check "tag at the newest: current" "v2.0.0 v2.0.0 v2.0.0 current" "$(row block)"
check "commit: the default branch moved" "update" "$(row sha | awk '{ print $4 }')"
check "a tag that is not a version" "unversioned" "$(row word | awk '{ print $4 }')"
check "a branch never fetched is behind" "behind" "$(row follow | awk '{ print $4 }')"
check "a layer filter limits the rows" "1" "$(dcf-registry outdated block 2>&1 | grep -c '^block ')"

dcf-registry update --dry-run >/dev/null 2>&1
check "dry run writes nothing" "1" "$(grep -c 'tag: v1.0.0' .devcontainer/registry.yml)"
out="$(dcf-registry update 2>&1)"
contains "update says what it moved" "$out" "tag v1.0.0 -> v1.10.0"
contains "flow map edited" "$(cat .devcontainer/registry.yml)" "tag: v1.10.0 }"
contains "commit pin keeps its length" "$(cat .devcontainer/registry.yml)" "commit: $(g rev-parse HEAD | cut -c1-7)"
contains "a pin at the newest is left" "$(cat .devcontainer/registry.yml)" 'tag: "v2.0.0"'
contains "the major waits" "$(dcf-registry update 2>&1)" "newer major"
dcf-registry update flow --major >/dev/null 2>&1
contains "--major crosses it" "$(cat .devcontainer/registry.yml)" "tag: v2.0.0 }"
check "a second update has nothing to do" "1" "$(dcf-registry update 2>&1 | grep -c 'nothing to update')"

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
