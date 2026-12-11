# liz-std-c4 checklist

Report each line as met, partly met or missing, with the file and line it rests on.

| # | Check | Rests on |
|---|---|---|
| C4-1 | `docs/architecture/02-c4.md` exists | the file |
| C4-2 | Front matter has all seven doc-control fields; `owner` is a role | the front matter |
| C4-3 | `next_review` is in the future and no more than a year after `last_reviewed` | the front matter |
| C4-4 | No file named in `review_trigger` changed after `last_reviewed` without a review | git log of those paths |
| C4-5 | A level 1 view exists with every external system and labelled relationships | the document |
| C4-6 | A level 2 view exists with every container and data store, each with its technology | the document |
| C4-7 | Every container has a level 3 view | the document |
| C4-8 | Anything not built is marked `(planned)` | the document, against the code |
| C4-9 | Each view lists the files it rests on | the document |
| C4-10 | No person's name, client name, secret or token appears | the document |
