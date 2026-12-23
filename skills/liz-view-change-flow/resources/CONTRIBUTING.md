# Contributing

This guide is for anyone contributing, human or agent. The operator owns issues. Agents own
sub-issues and pull requests. If a change went through this flow, it can be traced and reversed.

It is Liz's default guide (`liz-view-change-flow`), which meets the Office's change-flow policy
(POL-CHANGE-FLOW). What this repository adds is in [In This Repository](#in-this-repository).

## Work Items

| Item | What it is | Opens it | Moves it | Closes it |
|---|---|---|---|---|
| Issue | What should change and why | Anyone, in the Backlog | The operator | The operator, after the hand-off |
| Sub-issue | One unit of work under an issue | The agent | The agent | Its merged pull request |
| Pull request | The change for one sub-issue | The agent | The agent | Its merge |

Work is tracked as issues in this repository. An issue's type is its label: `story`, `bug` or
`idea`. Open issues show in the org-wide issue views (see [Seeing the Work](#seeing-the-work)).

Each thread of work has an **initiative**: a parent issue whose sub-issues, in any Liz
repository, are its work. Its page is the view of the thread.

## The Flow

The stage is the issue's **Status** field, never a label.

| Stage | Issue (the operator sets it) | Sub-issue (the agent sets it) |
|---|---|---|
| Backlog | Anyone opens it | The agent creates it under the issue |
| Todo | The operator grooms it | The agent plans it |
| In progress | The operator assigns an agent | The agent starts the branch |
| In review | The agent has handed it back | The agent opens the pull request |
| Done | The operator closes it | The merged pull request closes it |

Work that stops without being done is closed as *Not planned* or *Duplicate*.

- **Blocked** is a dependency, not text: mark it with "blocked by" on the issue.
- **Waiting on the operator** shows by Status: the issue or sub-issue is In review. A pull request
  that needs the operator's merge is found through its sub-issue's Status.

## Rules

1. **No work without an issue.** Every sub-issue belongs to an issue.
2. **Agents may open issues, but only in the Backlog.** They never label, move, edit or close an
   issue. They may comment on it.
3. **Agents start only on issues whose Status is In progress and that are assigned to them.**
4. **One sub-issue, one branch, one pull request.** The branch is
   `<sub-issue-number>-<short-description>`. The pull request says `Closes #<sub-issue>`.
5. **Always squash merge**, so each change is one commit that can be reverted.
6. **Agents merge their own pull requests** once the checks pass, except those that wait for the
   operator's merge: a change to deployed state, and a slow-lane change to a rule (a new or
   tighter rule; the operator's merge ratifies it).
7. **No check is bypassed** without the operator's ruling, recorded. A stricter old check is never
   removed before its replacement exists and runs.
8. **Some actions never follow from a merge.** A deploy, a release, making anything public, and
   the others listed below each need the operator's ruling.
9. **Never commit** a secret, PHI, a person's email address, or any word on the redact list.
10. **Each unit of work leaves one ledger entry** (append-only): what was asked, what came out,
    its friction and its resources. It ends with the hand-off on the issue: Outcome, Outputs,
    Evidence, Friction, For the repository, Decisions needed.

## When Another Repository Takes an Issue

Another Liz repository, or the Boardroom, may promote one of this repository's issues to an
initiative, or take its work over. The issue stays where it is: no one moves or transfers it.

1. The other repository opens an issue of its own, with a **Source** line that links the original.
2. It comments on the original with a link back.
3. The operator here closes the original as replaced (*Duplicate*), or keeps it open as a
   sub-issue of the other repository's initiative.

## Undoing a Change

Find the squash commit and revert it with a new pull request, under its own sub-issue.

## Seeing the Work

| View | Query |
|---|---|
| Threads | `org:nabil-becker is:issue is:open no:parent-issue` |
| By stage | `org:nabil-becker is:issue is:open status:"In progress"` |
| Blocked | `org:nabil-becker is:issue is:open is:blocked` |
| Waiting on the operator | `org:nabil-becker is:issue is:open status:"In review"` |
| Open pull requests | `org:nabil-becker is:pr is:open author:@me` |

## In This Repository

Replace each `<...>` with this repository's own answer.

| Topic | Rule here |
|---|---|
| Checks | Every change passes `<the commit check>` and `<CI workflow>`. A failure blocks the merge. |
| Deployed state | `<paths whose merge changes what runs, or "none">` wait for the operator's merge. |
| Operator actions | `<apply, deploy, publish, ...>`: never from a merge; each needs the operator's ruling. |
| The ledger | `<where the ledger is kept>` |
| Redact list | `<where the redact list is kept>` |

## Changing This Flow

Propose a change to this repository's flow as an `idea` issue here. A change to what the policy
requires goes to the Boardroom (`nabil-becker/the-boardroom`). A rule this repository cannot meet
needs a dated waiver from the Office.
