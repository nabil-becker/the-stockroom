# liz-std-data-model checklist

Report each line as met, partly met or missing, with the file and line it rests on.

| # | Check | Rests on |
|---|---|---|
| DM-0 | `docs/architecture/06-data-model.md` exists with the doc-control front matter, not overdue | the file |
| DM-1 | Entities: every record shape the stack writes or relies on: manifests, entries, extracts, configuration records | the document |
| DM-2 | Schema and version: for each entity, where its schema is defined and its version; a shape defined only in code is named as such | the document |
| DM-3 | Keys: each entity's identifying key | the document |
| DM-4 | Relationships: each relationship with its cardinality | the document |
| DM-5 | Stores: which store holds each entity, grouped as in the data flows | the document |
| DM-6 | Current or planned: schemas decided but not built marked (planned) | the document |
| DM-7 | Sources: the files that define each entity | the document |
