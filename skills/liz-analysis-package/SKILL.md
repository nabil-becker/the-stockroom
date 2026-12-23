---
name: liz-analysis-package
description: Use when business readers need an analysis of an organisation's data, from a question to an approved package - the method written and approved, a run on the source, checks, a package folder (REVIEW.docx, a workbook with the rows, the source document, sql/) and the review loop with the reader. Not for a one-off query that answers a catalogue question, not for recording a ruling (the repository's decision skill) and not for a gap in the catalogue (its gap skill).
metadata:
  version: "1.0.0"
  tier: experience
---

*Imported from the work Office on 2026-12-23, not yet reviewed at home; to be trimmed.*

# liz-analysis-package

A question becomes a method, a run, checks, a package and an approval, in that order. This skill
is generic: it names no organisation, system or subject. What is specific to the repository it runs
in comes from its `ANALYSIS.md` (below). It is not a Practice primitive and locks nothing: a stack or
personal layer may replace it (`[skills/liz-analysis-package] @replace`).

## Local context: the repository's `ANALYSIS.md`

Before starting, read the repository's `ANALYSIS.md` (the root, then `docs/`). Its prose and the
documents it names are binding: the repository's principles, its agent rules, its glossary, the
decisions it records. Its optional front matter sets the rest; a key left out takes the default.

```yaml
---
analysis:
  binding: [docs/principles.md, CLAUDE.md, CONTEXT.md, LEXICON.md]  # read first; they win over this skill
  readers: the business readers inside <organisation>   # who packages are for, and where they are shared
  min_group: 20                      # the smallest group a narrative document may show (default 20)
  suppress: scripts/suppress.py      # the script that enforces min_group (none: say so, and do it by hand)
  terms: {user: customer}            # words to avoid -> the word to use; jargon columns get plain words
  work: work/<subject>               # questions file, requirements, method, runbook
  ledger: docs/ledger.md             # where a closed unit is recorded (none: skip that step)
  briefs: docs/briefs/brief.md       # the brief template for sub-agents (none: write the brief in full)
  decision_skill: record-decision    # records a ruling (none: write it in the questions file)
  gap_skill: file-gap                # files a gap in the catalogue (none: add it to the questions file)
  example: work/<first-subject>/rerun/   # a finished instance to copy the pattern of, never its subject
---
```

No `ANALYSIS.md`: stop and ask the operator for the binding documents, `min_group` and where work
lives before anything runs. `ANALYSIS.md` adds facts and narrows; it never loosens the rules below.

## Rules

- You MUST NOT send data from a source system, or anything derived from a row, to a third party.
  Row-level output passes only through scripts, never through a model's context.
- Row-level output MUST be written to a git-ignored folder and never committed. The README and every
  narrative document show no group under `min_group`, nor a total that reveals one by difference
  (`suppress`).
- You MUST NOT write a server name, a server alias, an email address, a credential or a person's
  name in any file. A reader's returned files carry their name in the comment metadata: keep them in
  a git-ignored folder.
- Use the repository's words (`terms`) and explain any jargon column in plain words.
- The run, the figures and the sentences about how they were made MUST stay in step: when the run
  changes, re-check every such sentence.

## 1. Before a run

1. **Question and readers.** Write the question in the reader's words, who reads it, who approves,
   and the decision it informs. Ask the operator in one line when the reading could be two.
2. **Questions file and requirements file.** Keep open questions and assumptions in
   `<work>/questions.md` (a numbered table: question, why it matters, who answers, what it blocks,
   status `open`, `awaiting confirmation` or `answered`; never delete or renumber a row) and the
   requirements in a BRD-style `<work>/BRD-<subject>.md` (MUST/SHOULD/MAY as RFC 2119; each
   requirement with a status word). A new gap goes to `gap_skill`.
3. **Method, written and approved before a run.** It states the calculation, each choice made
   without an explicit instruction, what a good result is, how the figures are checked, what
   triggers an iteration and what the next run should change against the last. No run, new level
   or changed parameter is iterated until the reader who reviews the method has seen it. Send it in
   advance; never walk through results live.
4. **Parameters with defaults,** recorded with every run: the period, and the data cut-off. The
   cut-off MUST match how the source was processed, so every side of the analysis rests on the same
   data (for example the date a batch was staged, not the date it was created). Say which date binds
   when two apply. A parameter replaced in the code MUST match exactly once, or the run stops.
5. **A guard on the inputs** before the run: the input has returned results, not only a status (for
   example, a share of blank values over a limit stops the run and names the share). A skip flag
   exists only for the operator's recorded ruling and is written into the run's record.
6. **A dry run** writes the effective code and the run record and connects to nothing.

## 2. The run

1. The export runs on the operator's machine under the operator's login, started by the operator or
   by an agent on the operator's ruling for that run. Its row-level output goes only to the run
   folder; an agent never prints or reads it. Nothing runs unattended.
2. Queries on shared servers MUST be narrow (one period or one table at a time), sequential, one
   call at a time, with a stop on anything slow: one wide query can hold a shared server for hours.
3. The runner records, in a run folder named by timestamp: the parameters (and whether each was given
   or derived), the guard result, the effective code as run, the SHA-256 of the stored and the
   effective code, each output's row count and SHA-256, and start and end times. It prints file
   names, parameters and counts of `min_group` or more only, never a server name, an id or a row.
4. A past run MUST be auditable from its folder: hash the effective code against the record; diff it
   against the stored code (only the parameter lines differ); rerun the checks.

## 3. Checks

1. Scripts rebuild every figure from the rows (not from the query's own totals): counts,
   reconciliations, means and any rule the method states. Each check MUST be shown able to fail: a
   test with synthetic data and one planted error per check, exit 1 on each. Exit codes: 0 all
   passed, 1 a check failed, 2 a file missing or malformed.
2. A second AI model reviews the method, and later the results, read-only, given the code and
   aggregates and not the main session's conclusions. That review stays in the ledger and is never
   cited in the package.
3. Say plainly what checked the work: "a script", "a second AI model" or a named role. The words
   "independent", "validated" and "verified" MUST NOT appear in a package unless a script or a person
   did it and the sentence says which; the build refuses them without a marker.
4. Before the operator reads it, search the package for "review", "checked", each avoided word in
   `terms` and the words above; make each say who or what did it.

## 4. The package

A folder of deliverables only, git-ignored and never committed, shared with `readers` inside the
organisation:

```
<package>/
  REVIEW.docx              the only Word document; sent to the reader clean
  <subject>-workbook.xlsx  the rows behind every figure, and live formulas that rebuild them
  <source document>        the vendor's or source's own document, if the work rests on one
  sql/                     the code exactly as run (hashes equal the run record's effective hashes)
```

The README, in this order (answers first; the reader's questions as headings; as short as the
answers allow):

1. Title.
2. **In this package**: each file in a line.
3. **What we are asking you**: one sentence of purpose, then **Decisions**, a table with Proposed and
   Rests on columns. Do not list the reader's own questions back to them.
4. **Summary**: bullets that link to short sections; any approval asked for as a callout.
5. **Data and results**: opens with the assumptions table (decided / assumed / no source) with a
   column "If it is wrong"; then the run as bullets; then tables. Every figure names its workbook
   sheet and column.
6. **Sources**: only ones the reader can reach.

Build it from a Markdown source by a script (skeleton: `resources/README-template.md` in this skill;
`example`, when set, has a builder to copy). The source is git-ignored beside the run when it holds
aggregates; its front matter has `run: <run folder>`. The build MUST refuse (exit 1, nothing built)
on a run name that is not the front matter's, on `sql/` hashes that differ from the run's effective
hashes, and on a banned word without a marker. Show each refusal able to fire once.

## 5. The review loop

1. The main session builds the clean document, then a tracked copy compared against the version the
   reader was last sent. The build MUST check that accept-all gives the new text and reject-all gives
   the old; do not use a copy that fails.
2. The main session and the operator review the tracked copy, outside the package. The operator's
   edits go back into the Markdown source; when the operator approves, the clean build goes into the
   package as `REVIEW.docx`. Keep a copy of exactly what the reader was sent: the next tracked copy
   compares against it.
3. The reader receives the clean `REVIEW.docx` and tracks their own changes and comments.
4. Their returned files go to a git-ignored folder (a `.gitignore` in it holding `*` and
   `!.gitignore`; a folder name alone ignores nothing). The main session reads them, answers each
   comment, and a sub-agent applies the edits; the loop repeats from step 1 against the clean
   version they were sent.
5. An estimate given to the operator MUST say its base; never mix two bases in one figure.

## 6. After approval

1. Record each ruling with `decision_skill`: the reader's words, as a role; update the questions file
   and the requirement it settles.
2. The approvals the package asks for are named in it, with who gives them (a role). An agent never
   approves its own package.
3. Then publish, inside the organisation, by the means the operator rules; never make anything
   public or add a remote without a ruling.
4. State what reopens it: an open question whose answer changes results, or a new period (a rerun is
   a new round of this skill: a new run folder, a new method check against the last, the expected
   change stated). Each package has a runbook for the next run.

## 7. Units, delegation and the ledger

- One document iteration is one unit: edits on one branch, no commit or ledger entry per edit; close
  once when the operator says done, with one entry quoting each request.
- The main session judges (the most capable model available); a second AI model reviews; sub-agents
  write the code and the documents, each checked by the main session; scripts check and build. Brief
  sub-agents from `briefs` and put a pointer to the binding documents in every brief. Each
  sub-agent's tokens are logged.
- Ledger entry (`ledger`): asked, out (run folder name, package, branch), evidence (check output,
  "N passed, M failed"), friction, resources (the session's context at the close and each
  sub-agent's tokens). Name the handle.

## Done when

- [ ] The method was approved before the run; the question and readers are written.
- [ ] Parameters, guard, effective code and hashes are in the run folder; no server name anywhere.
- [ ] Row-level output is git-ignored; nothing went through a model or to a third party.
- [ ] Every check was shown able to fail; the package says what checked the work.
- [ ] Package layout and README order are as above; each figure names its sheet and column.
- [ ] The build refused each planted fault; the clean `REVIEW.docx` is in the package.
- [ ] The reader's returned files are in the git-ignored folder; each comment is answered.
- [ ] Rulings are recorded; approvals are named; the reopening conditions are stated.
- [ ] The ledger entry is written; the commit check passed, not bypassed.
