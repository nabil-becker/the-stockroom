# liz-std-lifecycles checklist

Report each line as met, partly met or missing, with the file and line it rests on.

| # | Check | Rests on |
|---|---|---|
| LC-0 | `docs/architecture/05-lifecycles.md` exists with the doc-control front matter, not overdue | the file |
| LC-1 | Data classes: every class the stack holds, matching the classes it declares | the document |
| LC-2 | Stages: for each class: create, store, use, share, archive, destroy, each with where it happens and who acts | the document |
| LC-3 | Retention: for each class a retention period and its rule; `unknown` is allowed only as a recorded gap | the document |
| LC-4 | Disposal: how each class is destroyed or why it cannot be, and who gives the word | the document |
| LC-5 | Process lifecycles: for each kind of thing the stack runs, its states, transitions, triggers, what is recorded and its end states | the document |
| LC-6 | Managed documents: the stack's own documents follow `liz-doc-control` | the document |
| LC-7 | Register: one table: class, owner, sensitivity, system of record, retention, disposal, gap | the document |
| LC-8 | Changes from today: marked `(planned)` or `(planned: ...)`, and no other way | the document |
