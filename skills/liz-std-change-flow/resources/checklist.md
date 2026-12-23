# liz-std-change-flow checklist

Source: nabil-becker/the-boardroom POL-CHANGE-FLOW 1.2.0. Report each line as met, partly met or
missing, with the file and line it rests on. Judge what is stated, never the words.

| # | Check | Rule | Rests on |
|---|---|---|---|
| CF-1 | `CONTRIBUTING.md`, `Taskfile.yml`, `registry.yml` and `AGENTS.md` are at the root; other agent files only point to `AGENTS.md` | CHG-FLOW-1 | the root; the other agent files |
| CF-2 | Work is tracked as issues; where an issue's type is read; open issues show in the org-wide views | CHG-FLOW-2 | `CONTRIBUTING.md` |
| CF-3 | Who opens, moves and closes the issue, the sub-issue and the change; how another repository can promote one of its issues to an initiative or take it over | CHG-FLOW-3 | `CONTRIBUTING.md` |
| CF-4 | The stage is read from Status, never a label; the stages are named with who sets each | CHG-FLOW-4 | `CONTRIBUTING.md`; no stage labels on issues |
| CF-5 | Each thread of work has an initiative, a parent issue whose sub-issues are its work | CHG-FLOW-5 | `CONTRIBUTING.md` |
| CF-6 | A waiting work item is marked blocked-by on the issue, not only in text | CHG-FLOW-6 | `CONTRIBUTING.md` |
| CF-7 | Waiting on the operator shows by Status: the issue or sub-issue is In review, and a pull request needing the operator's merge is found through its sub-issue's Status, not by a review request | CHG-FLOW-7 | `CONTRIBUTING.md` |
| CF-8 | One unit of work, one branch, one change; a change is undone by a new change that reverts it | CHG-FLOW-8 | `CONTRIBUTING.md` |
| CF-9 | Who may merge; deployed state and slow-lane rule changes wait for a person's merge | CHG-FLOW-9 | `CONTRIBUTING.md` |
| CF-10 | The checks are named; none is bypassed without the operator's recorded ruling | CHG-FLOW-10 | `CONTRIBUTING.md` |
| CF-11 | A stricter old check never lapses before its replacement exists and runs | CHG-FLOW-11 | `CONTRIBUTING.md`; history of the checks |
| CF-12 | The actions that never follow from a merge and need the operator's ruling are listed | CHG-FLOW-12 | `CONTRIBUTING.md` |
| CF-13 | One append-only ledger entry per unit of work, with friction and resources; the hand-off ends it | CHG-FLOW-13 | `CONTRIBUTING.md` |
| CF-14 | Secrets, PHI, a person's email address and redact-list words never go in | CHG-FLOW-14 | `CONTRIBUTING.md` |
| CF-15 | How to propose a change to the flow: the repository's issues, or the Office | CHG-FLOW-15 | `CONTRIBUTING.md` |
| CF-16 | Nothing in `CONTRIBUTING.md` contradicts an item above | all | `CONTRIBUTING.md` |
