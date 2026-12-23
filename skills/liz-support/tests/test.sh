#!/bin/sh
set -eu
dir="$(dirname "$0")/.."
grep -q '^name: liz-support$' "$dir/SKILL.md"
grep -q '^allowed-tools: ' "$dir/SKILL.md"
grep -q 'SUPPORT_BACKLOG_REPO' "$dir/SKILL.md"
grep -q 'SECURITY.md' "$dir/SKILL.md"
grep -q '^## Local context' "$dir/SKILL.md"
if grep -qi 'liz-stockroom' "$dir/SKILL.md"; then
  echo "liz-support is generic; it names no repository" >&2
  exit 1
fi
grep -q '^\[skills/liz-support\]$' "$dir/liz-support.layer"
if grep -q '^lock ' "$dir/liz-support.layer"; then
  echo "liz-support is not a primitive; it locks nothing" >&2
  exit 1
fi
