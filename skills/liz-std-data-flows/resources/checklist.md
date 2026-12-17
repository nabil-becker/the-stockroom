# liz-std-data-flows checklist

Report each line as met, partly met or missing, with the file and line it rests on.

| # | Check | Rests on |
|---|---|---|
| DF-0 | `docs/architecture/04-data-flows.md` exists with the doc-control front matter, not overdue | the file |
| DF-1 | Level 0: the stack as one process with every external entity and every flow in or out, each labelled with the data item | the document |
| DF-2 | Level 1: the stack's numbered processes and data stores (D1, D2, ...), with every flow between them | the document |
| DF-3 | Trust boundaries: every boundary a flow crosses (machine, tenant, organisation, client room), drawn and named | the document |
| DF-4 | Storage tiers: each store's tier (Git, shared folder, personal folder, working set; ADR 0022) | the document |
| DF-5 | Leak paths: every flow that leaves the cluster or the LAN, with its guard or its gap | the document |
| DF-6 | Restricted data: where PHI or client material flows, and the control on each such flow | the document |
| DF-7 | Sources: the files each diagram rests on | the document |
| DF-8 | Changes from today: marked `(planned)` or `(planned: ...)`, and no other way | the document |
