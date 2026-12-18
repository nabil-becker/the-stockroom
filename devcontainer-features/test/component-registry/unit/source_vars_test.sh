#!/usr/bin/env bash
# Docker-free, network-free tests of release 2.7.0 (ADR-0102): per-person variables in a source.
# ${COMPONENT_REGISTRY_VAR_<NAME>} in url (a local git repository), path (a path source) and remote
# (a stub cloud-folder source) is replaced by that setting, read like COMPONENT_REGISTRY_WHOAMI (the
# root .env, .devcontainer/.env, the environment, the task variable); a changed value fetched again;
# a ${ in branch, tag or commit refused; a variable without the prefix, a malformed name or an
# unclosed ${ refused (a secret never echoed); a value that is not one path segment refused, naming
# the variable and where it came from but never the value; an unset variable leaving its layer not
# fetched while resolve goes on, and failing resolve when the layer is required; version and
# explain showing the expanded source. Part of `task test:component-registry-unit`.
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
echo 2.7.0 > "$T/share/version"
# A stub cloud-folder source: the folder <remote> under $T/cloud, its args logged.
cat > "$bin/registry-source-cloud-folder" <<EOF
#!/usr/bin/env bash
verb="\$1"; shift; id="\$1"; shift
[ "\$verb" = fetch ] && { dest="\$1"; shift; }
remote=''
for a in "\$@"; do case "\$a" in remote=*) remote="\${a#remote=}" ;; esac; done
printf '%s %s\n' "\$verb" "\$*" >> "$T/cloud.log"
[ -d "$T/cloud/\$remote" ] || { echo "no folder \$remote" >&2; exit 1; }
case "\$verb" in
  version) cat "$T/cloud/\$remote"/*.layer | cksum | cut -d' ' -f1 ;;
  fetch) cp -R "$T/cloud/\$remote/." "\$dest/" ;;
esac
EOF
chmod +x "$bin/registry-source-cloud-folder"
unset COMPONENT_REGISTRY_VAR_HANDLE COMPONENT_REGISTRY_VAR_TEAM GH_TOKEN
export PATH="$bin:$PATH" COMPONENT_REGISTRY_SHARE_DIR="$T/share" COMPONENT_REGISTRY_BASE_DIR="$T/nobase"

layerfile() { # layerfile <folder> <skill> <text>
  mkdir -p "$1"; printf '[skills/%s]\nbody:text = %s\n' "$2" "$3" > "$1/main.layer"
}
# Per-person folders for a path source, git repositories and cloud folders
layerfile "$T/people/alice" alice-path "alice's path layer"
layerfile "$T/people/bob" bob-path "bob's path layer"
for who in alice bob; do
  layerfile "$T/gitsrc/$who" "$who-git" "$who's git layer"
  git -C "$T/gitsrc/$who" init -q && git -C "$T/gitsrc/$who" add -A && git -C "$T/gitsrc/$who" commit -qm init
  layerfile "$T/cloud/registry/$who" "$who-cloud" "$who's cloud layer"
done
layerfile "$T/shared" shared "the shared layer"

C="$T/case"; mkdir -p "$C/repo/.devcontainer"; cd "$C/repo" || exit 1
export COMPONENT_REGISTRY_STATE_DIR="$C/state"
list() { printf 'layers:\n%s' "$1" > .devcontainer/registry.yml; }
res() { out="$(dcf-registry resolve --as "${1:-/Corp/me}" 2>&1)"; rc=$?; echo "$out" >> "$T/resolve.log"; }
V="$C/state/view"
lsv() { find "$V/skills" -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//'; }

ALL="  - id: shared
    at: /Corp
    sources:
      - { kind: path, path: \"$T/shared\" }
  - id: mine-path
    at: /Corp
    sources:
      - { kind: path, path: \"$T/people/\${COMPONENT_REGISTRY_VAR_HANDLE}\" }
  - id: mine-git
    at: /Corp
    sources:
      - kind: git
        url: \"file://$T/gitsrc/\${COMPONENT_REGISTRY_VAR_HANDLE}\"
        branch: main
  - id: mine-cloud
    at: /Corp
    sources:
      - { kind: cloud-folder, remote: \"registry/\${COMPONENT_REGISTRY_VAR_HANDLE}\" }
"

# ------------------------------------------------------- expansion in url, path, remote ----
list "$ALL"
printf 'COMPONENT_REGISTRY_VAR_HANDLE=alice\n' > .env
res
check "expanded: resolve succeeds (exit 0)" 0 "$rc"
check "expanded: path, url and remote each read the person's own layer" "alice-cloud alice-git alice-path shared" "$(lsv)"
contains "expanded: the cloud-folder source got the expanded remote" "$(cat "$T/cloud.log")" "remote=registry/alice"
lacks "expanded: no source got the unexpanded text" "$(cat "$T/cloud.log")" 'COMPONENT_REGISTRY_VAR'
check "layers.tsv: the expanded column for the git source" "url file://$T/gitsrc/alice" "$(awk -F'\t' '$2 == "mine-git" { print $13 }' "$V/layers.tsv")"
check "layers.tsv: where the value came from" "COMPONENT_REGISTRY_VAR_HANDLE in .env" "$(awk -F'\t' '$2 == "mine-git" { print $14 }' "$V/layers.tsv")"
check "layers.tsv: a source without a variable shows none" "-" "$(awk -F'\t' '$2 == "shared" { print $13 }' "$V/layers.tsv")"
grep -q "remote=registry/alice" "$C/state/copies/mine-cloud/1.meta"
check "the copy's pin holds the expanded remote" 0 "$?"

# version and explain show the expanded source
o="$(dcf-registry version 2>&1)"
contains "version: names the sources with variables" "$o" "sources with per-person variables (COMPONENT_REGISTRY_VAR_*):"
contains "version: the expanded path" "$o" "layer mine-path source 1 (path): path $T/people/alice (expanded from COMPONENT_REGISTRY_VAR_HANDLE in .env)"
contains "version: the expanded url" "$o" "layer mine-git source 1 (git): url file://$T/gitsrc/alice (expanded from COMPONENT_REGISTRY_VAR_HANDLE in .env)"
contains "version: the expanded remote" "$o" "layer mine-cloud source 1 (cloud-folder): remote registry/alice (expanded from COMPONENT_REGISTRY_VAR_HANDLE in .env)"
lacks "version: a source without a variable is not listed there" "$o" "layer shared source"
o="$(dcf-registry explain skills/alice-git --color never 2>&1)"
contains "explain: the expanded url and where it came from" "$o" "mine-git at /Corp, source 1 (git): fetched, "
contains "explain: the expanded url and where it came from (2)" "$o" ", url file://$T/gitsrc/alice (expanded from COMPONENT_REGISTRY_VAR_HANDLE in .env)"

# A changed value is another pin: fetched again, the other person's layer
printf 'COMPONENT_REGISTRY_VAR_HANDLE=bob\n' > .env
res
check "changed value: resolve succeeds (exit 0)" 0 "$rc"
check "changed value: the other person's layers, none of the first's" "bob-cloud bob-git bob-path shared" "$(lsv)"
contains "changed value: the git source fetched again" "$out" "layer mine-git source 1 (git): fetched"

# The value from .devcontainer/.env, the environment and the task variable
rm .env; printf 'COMPONENT_REGISTRY_VAR_HANDLE=alice\n' > .devcontainer/.env
res
check "from .devcontainer/.env: alice's layers" "alice-cloud alice-git alice-path shared" "$(lsv)"
check "from .devcontainer/.env: said in layers.tsv" "COMPONENT_REGISTRY_VAR_HANDLE in .devcontainer/.env" "$(awk -F'\t' '$2 == "mine-path" { print $14 }' "$V/layers.tsv")"
rm .devcontainer/.env
out="$(COMPONENT_REGISTRY_VAR_HANDLE=bob dcf-registry resolve --as /Corp/me 2>&1)"; rc=$?
check "from the environment: bob's layers" "bob-cloud bob-git bob-path shared" "$(lsv)"
check "from the environment: said in layers.tsv" "COMPONENT_REGISTRY_VAR_HANDLE in the environment" "$(awk -F'\t' '$2 == "mine-path" { print $14 }' "$V/layers.tsv")"
out="$(COMPONENT_REGISTRY_VAR_HANDLE_TASK_VAR=alice dcf-registry resolve --as /Corp/me 2>&1)"; rc=$?
check "from the task variable: alice's layers" "alice-cloud alice-git alice-path shared" "$(lsv)"

# Two variables in one value, text around them
mkdir -p "$T/people/team-a"; layerfile "$T/people/team-a/alice" two-vars "two variables"
list "  - id: two
    at: /Corp
    sources:
      - { kind: path, path: \"$T/people/team-\${COMPONENT_REGISTRY_VAR_TEAM}/\${COMPONENT_REGISTRY_VAR_HANDLE}\" }
"
printf 'COMPONENT_REGISTRY_VAR_HANDLE=alice\nCOMPONENT_REGISTRY_VAR_TEAM=a\n' > .env
res
check "two variables in one path: resolved" "0 two-vars" "$rc $(lsv)"
check "two variables: both sources said" "COMPONENT_REGISTRY_VAR_TEAM in .env; COMPONENT_REGISTRY_VAR_HANDLE in .env" "$(awk -F'\t' '$2 == "two" { print $14 }' "$V/layers.tsv")"

# -------------------------------------------------------------------- unset ----
list "$ALL"
rm -f .env
res
check "unset: resolve goes on (exit 0)" 0 "$rc"
check "unset: only the layer without a variable" "shared" "$(lsv)"
contains "unset: said per layer" "$out" "layer mine-git source 1 (git): not fetched (COMPONENT_REGISTRY_VAR_HANDLE is not set)"
check "unset: layers.tsv state" "not-fetched" "$(awk -F'\t' '$2 == "mine-path" { print $7 }' "$V/layers.tsv")"
check "unset: layers.tsv note" "COMPONENT_REGISTRY_VAR_HANDLE is not set" "$(awk -F'\t' '$2 == "mine-path" { print $9 }' "$V/layers.tsv")"
o="$(dcf-registry explain skills/shared --color never 2>&1)"
contains "unset: explain says not fetched and why" "$o" "mine-cloud at /Corp, source 1 (cloud-folder): not fetched (COMPONENT_REGISTRY_VAR_HANDLE is not set)"
o="$(dcf-registry version 2>&1)"
contains "unset: version says not fetched and why" "$o" "layer mine-path source 1 (path): not fetched (COMPONENT_REGISTRY_VAR_HANDLE is not set)"
printf 'COMPONENT_REGISTRY_VAR_HANDLE=\n' > .env
res
check "set empty is unset: resolve goes on" "0 shared" "$rc $(lsv)"
rm -f .env

list "$ALL  - id: mine-required
    at: /Corp
    required: true
    sources:
      - { kind: path, path: \"$T/people/\${COMPONENT_REGISTRY_VAR_HANDLE}\" }
"
before="$(readlink "$V")"
res
check "unset + required: resolve fails (exit 1)" 1 "$rc"
contains "unset + required: said with the variable" "$out" "layer mine-required source 1 (path) is required and was not fetched (COMPONENT_REGISTRY_VAR_HANDLE is not set"
check "unset + required: the view is left as it was" "$before" "$(readlink "$V")"
list "  - id: src-required
    at: /Corp
    sources:
      - { kind: path, path: \"$T/people/\${COMPONENT_REGISTRY_VAR_HANDLE}\", required: true }
"
res
check "unset + a required source: resolve fails (exit 1)" 1 "$rc"

# ------------------------------------------------------------------ refused ----
refused() { # refused <what> <source line> <expected text>
  list "  - id: bad
    at: /Corp
    sources:
      - $2
"
  res
  check "$1: refused (exit 2)" 2 "$rc"
  contains "$1: says why" "$out" "$3"
  contains "$1: names the line" "$out" ".devcontainer/registry.yml:5: layer bad source 1"
}
printf 'COMPONENT_REGISTRY_VAR_HANDLE=alice\n' > .env
refused "a variable in branch" "{ kind: git, url: \"file://$T/gitsrc/alice\", branch: \"\${COMPONENT_REGISTRY_VAR_HANDLE}\" }" "branch cannot hold \${...}: only url, path and remote expand"
refused "a variable in tag" "{ kind: git, url: \"file://$T/gitsrc/alice\", tag: \"v-\${COMPONENT_REGISTRY_VAR_HANDLE}\" }" "tag cannot hold \${...}"
refused "a variable in commit" "{ kind: git, url: \"file://$T/gitsrc/alice\", commit: \"\${X}\" }" "commit cannot hold \${...}"
refused "a variable in auth.secret" "{ kind: git, url: \"file://$T/gitsrc/alice\", branch: main, auth: { type: basic, user: u, secret: \"s/\${COMPONENT_REGISTRY_VAR_HANDLE}\" } }" "auth.secret cannot hold \${COMPONENT_REGISTRY_VAR_...}: only url, path and remote expand it"
export GH_TOKEN=ghp_doNotLeakThisValue
refused "a variable without the prefix" "{ kind: git, url: \"https://x:\${GH_TOKEN}@git.example.invalid/r.git\", branch: main }" "url names \${GH_TOKEN}, which has no COMPONENT_REGISTRY_VAR_ prefix"
lacks "a variable without the prefix: its value never shown" "$out" "ghp_doNotLeakThisValue"
unset GH_TOKEN
refused "HOME without the prefix" "{ kind: path, path: \"\${HOME}/layers\" }" "path names \${HOME}, which has no COMPONENT_REGISTRY_VAR_ prefix"
refused "a lower-case name" "{ kind: path, path: \"$T/people/\${COMPONENT_REGISTRY_VAR_handle}\" }" "after COMPONENT_REGISTRY_VAR_ a name holds upper-case letters, digits and _ only"
refused "the bare prefix" "{ kind: path, path: \"$T/people/\${COMPONENT_REGISTRY_VAR_}\" }" "after COMPONENT_REGISTRY_VAR_ a name holds upper-case letters, digits and _ only"
refused "an unclosed \${" "{ kind: path, path: \"$T/people/\${COMPONENT_REGISTRY_VAR_HANDLE\" }" "has a \${ that is not \${COMPONENT_REGISTRY_VAR_<NAME>} closed by }"
refused "a default value form" "{ kind: path, path: \"$T/people/\${COMPONENT_REGISTRY_VAR_HANDLE:-x}\" }" "has a \${ that is not"

for bad in 'a/b' '..' '.' 'a b' "x\$y"; do
  printf "COMPONENT_REGISTRY_VAR_HANDLE='%s'\n" "$bad" > .env
  refused "the value '$bad'" "{ kind: path, path: \"$T/people/\${COMPONENT_REGISTRY_VAR_HANDLE}\" }" "COMPONENT_REGISTRY_VAR_HANDLE (from COMPONENT_REGISTRY_VAR_HANDLE in .env) must be one path segment"
done
printf "COMPONENT_REGISTRY_VAR_HANDLE=secretish/value\n" > .env
refused "a bad value" "{ kind: path, path: \"$T/people/\${COMPONENT_REGISTRY_VAR_HANDLE}\" }" "must be one path segment"
lacks "a bad value: never echoed" "$out" "secretish"
rm -f .env
out="$(COMPONENT_REGISTRY_VAR_HANDLE=../up dcf-registry resolve --as /Corp/me 2>&1)"; rc=$?
check "a bad value from the environment: refused (exit 2)" 2 "$rc"
contains "a bad value from the environment: says where it came from" "$out" "COMPONENT_REGISTRY_VAR_HANDLE (from COMPONENT_REGISTRY_VAR_HANDLE in the environment) must be one path segment"
o="$(COMPONENT_REGISTRY_VAR_HANDLE=../up dcf-registry version 2>&1)"; rc=$?
check "version with a bad list: still exit 0" 0 "$rc"
contains "version with a bad list: one line" "$o" "sources: the layer list has problems; dcf-registry resolve says which"

# A $NAME without braces and a lone $ are plain text, as before
mkdir -p "$T/people/plain\$x"; layerfile "$T/people/plain\$x" plain-dollar "no braces"
list "  - id: plain
    at: /Corp
    sources:
      - { kind: path, path: \"$T/people/plain\$x\" }
"
res
check "a \$ without braces is plain text" "0 plain-dollar" "$rc $(lsv)"

echo "component-registry source vars: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
