---
name: flow-seal-record
description: "What a certification record holds: level, certified yes or no, and the date. Use when checking or setting a certification."
metadata:
  version: "0.1.0"
  tier: primitive
---

# Seal record

The architecture practice keeps one record per thing that can be certified:

`name | maturity level | certified: yes or no | date | where it is documented`

No scoring. The agent reads it and never writes a yes on the practice's behalf. If there is no record, treat it
as not certified. Where the records live, and the level needed, are not decided yet.
