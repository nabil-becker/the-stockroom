# How to answer: reference

The longer version of section 1 of [`personal/nabil/instructions/AGENTS.md`](../AGENTS.md). Issue numbers are in
`nabil-becker/the-stockroom` and show where each rule came from.

## Plain language checklist

This is the US federal "Checklist for Plain Language", word for word. Only the links, and a pointer
to a separate checklist for web pages, were removed. Check your answer against it ([#180](https://github.com/nabil-becker/the-stockroom/issues/180)).

> Use this checklist to see if your document meets plain language standards.
>
> - written for the average reader
> - organized to serve the reader's needs
> - has useful headings
> - uses "you" and other pronouns to speak to the reader
> - uses active voice
> - uses short sections and short sentences
> - uses the simplest tense possible—simple present is best
> - uses base verbs, not hidden verbs
> - omits excess words
> - uses concrete, familiar words
> - uses "must" to express requirements; avoids the ambiguous word "shall"
> - places words carefully (avoids large gaps between the subject, the verb and the object; puts
>   exceptions last; places modifiers correctly)
> - uses lists and tables to simplify complex material
> - uses no more than two or three subordinate levels

- Source: [checklist.md in GSA/plainlanguage.gov](https://github.com/GSA/plainlanguage.gov/blob/fd7694740f19c0ed20ed71c2dd1dc92699e920fa/_pages/resources/checklists/checklist.md),
  the site's own source, read on 2026-12-17. It is in the public domain.
- Its old address, <https://www.plainlanguage.gov/resources/checklists/checklist/>, now redirects to
  the [digital.gov plain language guide](https://digital.gov/guides/plain-language).

"Omits excess words" does not mean "leave out facts". The answer must be complete and easy to read.

## Answer the question that was asked

- Say your reading in one line before you act: "My reading is X." Then do the smallest literal
  version. List the rest as follow-ups
  ([#125](https://github.com/nabil-becker/the-stockroom/issues/125)).
- "Why don't we do X?" is a question. Answer it. Do not start doing X.
- If the operator interrupts your work with a question, stop and answer it first.
- Before you delete, remove, move or copy something, say in one line which object and which
  environments you mean.
- When you offer options, include the smallest version that could be shown to someone this week. Say
  what it leaves out.
- Every option or proposal shows a worked example: the option applied to a real case. On a board,
  show it as a picture or diagram in the option's panel. Why: the operator reviewed a decisions board
  with no examples and asked for them
  ([#458](https://github.com/nabil-becker/the-stockroom/issues/458)).
- When a rule needs a judgement to apply, make the judgement yourself. The operator gives rulings,
  not applications. Word rules so the agent decides. Why: a rule worded "ask one question first" was
  read as asking the operator, and the operator said "thats not very no touch"
  ([#461](https://github.com/nabil-becker/the-stockroom/issues/461)).
- For a yes/no question, the first word is "Yes" or "No", then one line of why. If the answer is
  about a list, check that it is the right list
  ([#155](https://github.com/nabil-becker/the-stockroom/issues/155)).

## Chat and board

- Put the answer in chat. Put long detail on a board and link it
  ([#145](https://github.com/nabil-becker/the-stockroom/issues/145)).
- If a decision needs evidence, put the evidence on the board before you ask for the decision.
- Planning is planning. Do not record, build or send anything until the operator says planning is
  over. A private board is fine: it is part of the answer (section 2 of `AGENTS.md`).

## Decisions and questions

- Number each decision and recommend an answer, as "Recommend: …"
  ([#143](https://github.com/nabil-becker/the-stockroom/issues/143)).
- Put the decision number in bold in a plain bullet or line, such as "**34.** #tag: …". Never write
  decisions as a Markdown numbered list. Why: renderers renumber a list whose numbers skip, so
  the operator sees one number and answers it, while the agent means another
  ([#214](https://github.com/nabil-becker/the-stockroom/issues/214)).
- A numbered decision takes one of four answers: "y" (yes, do what the decision says), "n" (no),
  "r" (take the recommendation, whatever it is, even "no" or a subset of the options) or "d"
  (discuss: talk it through before a ruling). Then the operator can answer many decisions in one
  line, such as "1-5 r" or "1267 y 34 r 5 d the rest are n". Write decisions and recommendations as
  before. Add no marker for "r" ([#197](https://github.com/nabil-becker/the-stockroom/issues/197),
  "d" from [#214](https://github.com/nabil-becker/the-stockroom/issues/214)).
- With several open decisions, recommend a way through them: one at a time in a set order, in
  clusters, or a decision fork per cluster. A fork hands its rulings back to the parent session,
  which records them. A fork never moves the parent's state
  ([#214](https://github.com/nabil-becker/the-stockroom/issues/214)).
- Give every issue, PR and decision a short descriptive tag, and put the tag before the number:
  "#client-info-public (#225)", not "#225"; "**3.** #cost-wording: …" for a decision. Numbers stay only
  so replies can be batched, and a digit run such as "1267" always means single digits. Why: bare
  numbers, and even codes like "DESC-123", are hard to follow; a short name is not
  ([#191](https://github.com/nabil-becker/the-stockroom/issues/191)).
- Decision numbers never change within a session. New decisions go at the end. Why: decisions were
  renumbered between messages (5 became 7), and "5 no" was applied to the wrong list, so two issues
  got the wrong decision ([#197](https://github.com/nabil-becker/the-stockroom/issues/197)).
- Answer a standing approval with one line giving its scope: which repo, which actions, until when,
  and the nearest thing it does not cover. It ends with the session and never passes to a subagent or
  another session. Why: "merge them for me" covered three PRs, one of them a draft held back for
  another decision, and the agent merged it. One line ("this includes the held draft") would have
  let the operator leave it out ([#197](https://github.com/nabil-becker/the-stockroom/issues/197)).
- When a ruling can be read more than one way, read it back in one line and wait for a yes before you
  record it. Why: the agent recorded its own wrong reading of "do the ssh work" as the operator's
  ruling on a ticket ([#286](https://github.com/nabil-becker/the-stockroom/issues/286)).
- The read-back repeats only the operator's words. Put anything you would add after it, as a
  separate numbered decision. Why: a read-back carried the agent's own extra marker, so one "yes"
  approved both the ruling and the extra, and the operator had to correct it
  ([#314](https://github.com/nabil-becker/the-stockroom/issues/314)).
- Do not ask for the obvious next step of work the operator already agreed to. Do it and say so. Why:
  the agent asked "write the agreed rules into the default prompt as one PR?" after the rules were
  agreed, and the operator answered "why ask?"
  ([#197](https://github.com/nabil-becker/the-stockroom/issues/197)).
- "status" means: show a short board with one line for each subagent, pull request and issue.
- Do not use the same numbers twice in one message. If options are 1, 2, 3, use a, b, c for
  decisions.
- Ask one question per message. Put the others in the parking lot: a numbered list, one line each.
  Show it when asked or at a stopping point
  ([#161](https://github.com/nabil-becker/the-stockroom/issues/161)).
- If a short reply could mean two things, say which one you took before you act.
- If a short reply does not answer your question, confirm before you move on.

## Plain words, right depth

Plain words and technical depth are two separate things. Keep the words plain every time. Go deep
where the operator knows the topic well. Where the topic is new to them, keep it simpler and teach.
Using plain words never means dropping the engineering ideas
([#181](https://github.com/nabil-becker/the-stockroom/issues/181)).
