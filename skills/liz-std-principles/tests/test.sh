#!/bin/sh
set -eu
dir="$(dirname "$0")/.."
grep -q '^name: liz-std-principles$' "$dir/SKILL.md"
grep -q '^allowed-tools: ' "$dir/SKILL.md"
grep -q '^\[skills/liz-std-principles\]$' "$dir/liz-std-principles.layer"
grep -q '^lock body$' "$dir/liz-std-principles.layer"
grep -q '^lock files$' "$dir/liz-std-principles.layer"
# The text is the Boardroom's, word for word: never edited here. The checksum is the Office's
# (the-boardroom docs/principles/aof-principles.md.sha256); a new text comes only from the Office.
expected=52bb31e8707064f431c714a65a5b7c436bc4cb2b1b4af5334880757bdbec7ffa
actual="$(sha256sum "$dir/resources/aof-principles.md" | cut -d ' ' -f 1)"
if [ "$actual" != "$expected" ]; then
  echo "resources/aof-principles.md is not the Office's text (sha256 $actual)" >&2
  exit 1
fi
(cd "$dir/resources" && sha256sum -c --status aof-principles.md.sha256) || {
  echo "resources/aof-principles.md.sha256 does not match aof-principles.md" >&2
  exit 1
}
