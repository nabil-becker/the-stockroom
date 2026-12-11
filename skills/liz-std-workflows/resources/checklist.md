# liz-std-workflows checklist

Report each line as met, partly met or missing, with the file and line it rests on.

| # | Check | Rests on |
|---|---|---|
| WF-0 | `docs/architecture/03-workflows.md` exists with the doc-control front matter, not overdue | the file |
| WF-1 | Workflow list: every recurring process that changes the stack or its data, named | the document |
| WF-2 | Swimlanes: for each workflow, its steps in lanes, one lane per role; decisions shown as gates with their outcomes | the document |
| WF-3 | Roles: named by role, never by a person; say when one person holds several roles | the document |
| WF-4 | RACI per workflow: one row per activity, one column per role; exactly one A per row | the document |
| WF-5 | RACI summary: one row per workflow for the whole stack, same role columns | the document |
| WF-6 | Current or planned: steps not built yet marked (planned) | the document |
| WF-7 | Sources: the files each workflow rests on | the document |
