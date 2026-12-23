#!/bin/sh
set -eu
dir="$(dirname "$0")/.."
grep -q '^name: liz-analysis-package$' "$dir/SKILL.md"
grep -q '^## Local context' "$dir/SKILL.md"
grep -q 'ANALYSIS.md' "$dir/SKILL.md"
test -s "$dir/resources/README-template.md"
grep -q '^\[skills/liz-analysis-package\]$' "$dir/liz-analysis-package.layer"
if grep -q '^lock ' "$dir/liz-analysis-package.layer"; then
  echo "liz-analysis-package is not a primitive; it locks nothing" >&2
  exit 1
fi
# Generic: no organisation, client subject or patient wording.
if grep -Eiq 'patient' "$dir/SKILL.md" "$dir/resources/README-template.md"; then
  echo "liz-analysis-package is generic; it names no organisation or subject" >&2
  exit 1
fi
