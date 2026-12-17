# liz-std-network checklist

Report each line as met, partly met or missing, with the file and line it rests on.

| # | Check | Rests on |
|---|---|---|
| NW-0 | `docs/architecture/07-network.md` exists with the doc-control front matter, not overdue | the file |
| NW-1 | Zones: every network and hosting zone the stack uses (machine, container engine, cluster, namespace, VLAN), nested as they are | the document |
| NW-2 | Nodes: every host, container, service and store, each in its zone | the document |
| NW-3 | Links: each connection with its protocol and port, or its mount | the document |
| NW-4 | Exposure: for each node, what it accepts from outside its zone (ports, ingress, public endpoints); state plainly when nothing is | the document |
| NW-5 | Identity: for each node, the identity it runs as and the identities that reach it | the document |
| NW-6 | Deployed or designed: anything designed in IaC with no evidence it is deployed is marked (planned) | the document |
| NW-7 | Sources: the IaC and configuration files each view rests on | the document |
