---
name: review-loop
description: >-
  Use only when the user explicitly asks for a Fable and Astra review, a review loop, or graded
  reviews until 8/10. Runs up to 3 rounds of parallel graded reviews, triages and fixes findings
  between rounds, and escalates design decisions to the user.
---

# Review Loop

Get a change to at least 8/10 from two independent reviewers, Fable and Astra, in at most 3 rounds,
without letting the fixes balloon the change.

## Setup

1. Pin down what is under review: a PR, a branch, or local work. Reviewers run in their own
   worktree, so they only see commits. If the work is uncommitted, commit it on a branch first (not
   `main`); ask if the user has not cleared committing.
2. Record the base, the head SHA, and the requirements: the user's request, the PR description, and
   anything settled in conversation. Reviewers judge "meets requirements" against this, so write it
   down plainly, including what is deliberately out of scope.

## Each round

1. **Review.** Start both reviewers in parallel, each as a new `delegate_task` with
   `role: "review"` and `isolation: "worktree"`:
    - Fable: `{"providerInstanceId": "claudeAgent", "model": "claude-fable-5-2"}`
    - Astra: `{"providerInstanceId": "codex", "model": "gpt-6.2-astra"}`

   If either is unavailable, say so and stop. Do not substitute another model or review it
   yourself. Use the brief below. From round 2 on, also give each reviewer the history: every
   earlier score, each finding and what happened to it (fixed, with the commit, or dismissed, with
   the reason). Ask them to confirm the fixes hold and to contest any dismissal they disagree with.

2. **Gate.** The change passes when both reviewers give an overall score of 8 or more. The
   criterion grades guide the fixes; they are not separate gates. If it passes, stop looping.

3. **Triage.** Verify every finding against the code yourself before acting. Put each into one
   bucket:
    - **Fix**: a real defect in scope. Fix it.
    - **Out of scope**: real, but belongs elsewhere. Do not fix; list it as a follow-up.
    - **Dismiss**: not real, or not worth the code it would add. Write down why.
    - **Ask**: a product or design decision, not a fix. Bring it to the user with the options and
      your recommendation, and wait for their answer before fixing anything it touches.

   Prefer the smallest fix. A fix that adds more code than the problem deserves fails the same
   scope and efficiency bar the reviewers apply.

4. **Fix.** Make small fixes yourself. Hand larger ones to a cheaper capable model (Opus) with the
   verified findings, then check its diff. Run the repo's checks, commit, and note the new head SHA
   for the next round.

## Stopping

- **Passed**: report the scores and move on with whatever the user asked for next (merge, deploy,
  hand back). The pass covers the reviewed SHA, plus any trivial change below. When merging, pin
  that head (`gh pr merge --match-head-commit <sha>`) so a later push cannot slip in.
- **Not passed after round 3**, or scores that are not converging (new findings each round, or
  reviewers pulling in opposite directions): stop. Do not merge. Bring it to the user for a
  decision.
- A trivial change after approval (copy, a one-line fix) does not need a new round. Say what
  changed and that you skipped re-review. Any other change needs a new round on its head.

## Reviewer brief

Fill in the brackets. Keep the repo specifics short: where to start reading and what must not be
touched.

```text
Review [PR <url> | branch <name>] in [repo] (base [base], head [sha]). This is a read-only review:
do not edit, commit, push, comment on GitHub or approve. Check out the head on a detached HEAD and
review `git diff [base]...HEAD`.

What the change is for: [requirements, including what is deliberately out of scope].

Read first: AGENTS.md / CLAUDE.md and [relevant docs]. The owner's standards: keep things simple
(YAGNI), strictness over flexibility, strong types, comments explain why, focused tests rather
than slop. You may run the repo's lint, typecheck and tests. Do not touch production, live
databases or anything shared. Verify each finding against the code before reporting it; no
speculative findings.

Grade each criterion 0-10:
- Requirements: does it do what was asked, all of it?
- Correctness: bugs, regressions, races.
- Edge cases: empty, missing, duplicate, concurrent, failing and boundary inputs.
- Security: auth, data exposure, injection, secrets, untrusted input.
- Scope: nothing beyond what was asked; no speculative features or drive-by refactors.
- Efficiency: as few lines of code as the job needs; no duplication or needless abstraction.
- Design: simple, consistent with the codebase, easy to read and change.

The overall score is your judgment, not an average. A finding that would add more code than its
risk justifies is a nit, not a blocker.

[Round 2+: history of earlier scores, findings and their outcomes.]

Output exactly:
SCORE: <overall 0-10>   (8 or more means mergeable as is or with only nits)
GRADES: requirements <n>, correctness <n>, edge cases <n>, security <n>, scope <n>,
efficiency <n>, design <n>
SUMMARY: <2-4 sentences>
FINDINGS: numbered, most severe first. Each: severity (blocker / major / minor / nit), criterion,
`file:line`, what is wrong, a concrete failure scenario, the smallest fix.
TO REACH 8: the findings that must be fixed for you to score it 8 or more.
```

## Report

After each round, a short table: reviewer, overall score, lowest criterion. When the loop ends:

- final scores from both reviewers
- what was fixed, what was dismissed and why, follow-ups left out of scope
- any open decision for the user
