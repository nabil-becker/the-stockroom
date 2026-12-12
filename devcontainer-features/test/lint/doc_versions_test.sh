#!/usr/bin/env bash
# Docker-free test of .github/scripts/check_doc_versions.py against a scratch tree: matching examples
# pass; a stale `register-engine version` line, a stale sign-packet version, a stale pin and a missing
# __version__ each fail; an old version under "## Changes" passes. Part of `task lint`.
# SCRIPT points the test at another copy of the script.
# shellcheck disable=SC2016
set -u

here="$(cd "$(dirname "$0")" && pwd)"
script="${SCRIPT:-$here/../../.github/scripts/check_doc_versions.py}"

T="$here/.doc_versions_scratch.$$"
trap 'rm -rf "$T"' EXIT
base="$T/src/register-engine"
mkdir -p "$base/registerengine" "$base/signpacket"
printf '__version__ = "1.2.3"\n' > "$base/registerengine/__init__.py"
printf '__version__ = "4.5.6"\n' > "$base/signpacket/__init__.py"

doc() { # <the line to put in NOTES.md>
  printf '# x\n\n%s\n' "$1" > "$base/NOTES.md"
  printf '# x\n\n%s\n\n## Changes\n\n### [0.0.1]\n\nregister-engine 0.0.1 (format v2, sign-packet 0.0.1), `:0.0.1`\n' "$1" > "$base/README.md"
}

pass=0 fail=0
run() { # <name> <expected exit> [expected text]
  local out rc want
  out="$(python3 -I "$script" "$T" 2>&1)"; rc=$?
  if [ "$rc" = "$2" ] && { [ -z "${3:-}" ] || printf '%s' "$out" | grep -qF -- "$3"; }; then
    pass=$((pass + 1)); echo "ok   - $1"
  else
    want="exit $2"; [ -n "${3:-}" ] && want="$want and \"$3\""
    fail=$((fail + 1)); echo "FAIL - $1 (expected $want, got exit $rc)"; echo "$out"
  fi
}

doc 'register-engine version   # register-engine 1.2.3 (format v2, sign-packet 4.5.6), then paths; pin (`:1.2.3`)'
run "examples that match the code pass, and old versions under Changes are skipped" 0 "match the code"

doc 'register-engine version   # register-engine 1.2.0 (format v2, sign-packet 4.5.6)'
run "a stale engine version fails with file:line" 1 "NOTES.md:3: shows register-engine 1.2.0, the code says 1.2.3"

doc 'register-engine version   # register-engine 1.2.3 (format v3, sign-packet 4.0.0)'
run "a stale sign-packet version fails" 1 "shows sign-packet 4.0.0, the vendored library says 4.5.6"

doc 'Pin an exact version (`:1.2.0`).'
run "a stale pin fails" 1 "pins \`:1.2.0\`"

rm "$base/signpacket/__init__.py"
doc 'nothing to check'
run "a missing __version__ fails" 1 "no __version__"

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
