#!/bin/sh
set -eu
dir="$(dirname "$0")/.."
grep -q '^name: liz-std-metamodel$' "$dir/SKILL.md"
grep -q '^allowed-tools: ' "$dir/SKILL.md"
grep -q '^\[skills/liz-std-metamodel\]$' "$dir/liz-std-metamodel.layer"
grep -q '^lock body$' "$dir/liz-std-metamodel.layer"
grep -q '^lock files$' "$dir/liz-std-metamodel.layer"
# Every entity in SKILL.md's table has its own section of fields.
for entity in Umbrella Stack Pillar Requirement Target 'Verified level' Waiver 'Friction report' \
    'Decision record' Release 'Managed document' 'Practice skill' 'Data class' Workflow Activity \
    Measure; do
  grep -q "^| $entity |" "$dir/SKILL.md" || { echo "$entity is not in SKILL.md's table" >&2; exit 1; }
  grep -q "^## $entity\$" "$dir/resources/entities.md" || { echo "no fields for $entity" >&2; exit 1; }
done
# Content, not form: the model names no recording tool or file format.
if grep -i -E -q 'ledger|agentic-register|json schema|\.csv|yaml front' "$dir/SKILL.md" "$dir/resources/entities.md"; then
  echo "liz-std-metamodel must not name a tool or format" >&2
  exit 1
fi
# The closed list of twelve activities (KDR-0006).
for activity in create update_fast update_slow retire purge release enforce attest exception review \
    measure improve; do
  grep -q "^| \`$activity\` |" "$dir/resources/entities.md" || { echo "no activity $activity" >&2; exit 1; }
done
