---
name: review-loop
description: >-
  Use only when the user explicitly asks for an Opus and Sol review, a review loop, or graded
  reviews until 8/10. Runs one review at a time (10 by default). Once a reviewer scores 8 or
  higher, only the other reviewer may review until both have scored at least 8.
---

# Review Loop

**Never ask a reviewer whose latest score is 8 or higher to review again while the other reviewer
is unscored or below 8.** This holds even after major fixes or a change of head.

## Setup

Use the user's round limit if specified, otherwise use 10. Each completed review counts as one
round toward the shared limit, including confirmation reviews.

1. Identify the PR, branch, or local work under review. Requesting a review loop authorizes you to
   commit the work under review and subsequent in-scope fixes locally without asking again. Respect
   any explicit limits from the user and leave unrelated changes out of every commit. Reviewers
   only see commits in their own worktrees, so commit any uncommitted work in scope before the
   first review. Before committing, use a local topic branch distinct from the repository's default
   branch and `main`. Create one if needed. For an existing PR, keep its original head repository
   and branch as the push target even if the local branch has a different name.
2. Record the base, the head SHA, and the requirements: the user's request, the PR description, and
   anything settled in conversation. Reviewers judge "meets requirements" against this, so write it
   down plainly, including what is deliberately out of scope.

## Each review

After a context reset, reconcile the table with the delegation history before picking anyone. If a
review is running, wait for it. If it finished, record any missing result in its original round and
resume triage or stopping. Never launch a replacement just because a row is missing.

1. **Pick the reviewer before every delegation.** Read the last Overall entry for each reviewer
   from the full review table, including after a context reset. Keep each score and its reviewed
   head across commits. Apply the first matching rule:
    - **Both latest scores are below 8** (missing scores count as below 8). Start with Sol, then
      alternate.
    - **Exactly one latest score is 8 or higher.** Send every round to the other reviewer, even
      consecutive rounds. Skip all freshness checks.
    - **Both latest scores are at least 8.** Only now check freshness. A score stays current if
      every intervening commit only fixed minor findings or nits. If both are current, stop.
      Otherwise ask the reviewer with the oldest stale score to confirm. If they drop below 8, keep
      sending them every round until they recover or the loop stops.

   For example, Sol 7 → Opus 8 → Sol 7 → **Sol again**. Even if Sol's fixes made Opus's score
   stale, Opus can only confirm after Sol scores at least 8. The same rule applies in reverse.

2. **Review.** Record the round, reviewer and head as pending before dispatch. Save the returned
   task ID with that round. On completion, replace pending with the verdict and grades immediately.
   Count each completed round once. Start the reviewer as a new `delegate_task` with
   `role: "review"` and `isolation: "worktree"`:
    - Sol: `{"providerInstanceId": "codex", "model": "gpt-6.2-sol"}`
    - Opus: `{"providerInstanceId": "claudeAgent", "model": "claude-opus-5-5"}`

   If it is unavailable, say so and stop. Do not substitute another model or review it yourself.
   Use the brief below. From the second review on, also give the history from both reviewers: each
   earlier finding, including every item on their "to reach 8" lists, and what happened to it
   (fixed, with the commit, or dismissed, with the reason). Leave out earlier scores and grades so
   they cannot anchor the new score, even if that means more rounds. The criterion grades guide the
   fixes; only the overall score gates.

   If the reviewer returns `VERDICT: reject`, stop the loop at once (see Stopping).

3. **Triage.** Verify every finding against the code yourself before acting. Put each into one
   bucket:
    - **Fix**: a real defect in scope. Fix it.
    - **Out of scope**: real, but belongs elsewhere. Do not fix; list it as a follow-up. If it is a
      blocker or major, it still caps the score, so treat it as Ask instead.
    - **Dismiss**: a false positive, or a minor or nit whose cost outweighs the benefit. Record the
      evidence. Verified blockers and majors stay open and cap the score until fixed. Use **Fix**
      or **Ask** for them.
    - **Ask**: a product or design decision, not a fix. Bring it to the user with the options and
      your recommendation, and wait for their answer before fixing anything it touches.

   Check disputed exclusions against the invariant. If a valid case conflicts with an explicit user
   restriction, use **Ask** before expanding scope.

   Prefer the smallest fix that resolves the underlying cause across supported cases. Check a
   second case that would defeat a one-off patch, or verify why no distinct valid case exists.
   Where practical, cover the applicable cases in a focused regression test.

4. **Fix.** Make small fixes yourself. For larger fixes, give the verified findings to a cheaper
   capable model other than Sol or Opus, then check its diff. Run the repo's checks locally,
   commit, and note the new head SHA for the next review. Do not push: reviewers read local
   commits, and every push burns CI minutes.

## Stopping

After each graded review, continue until both reviewers pass or the round limit is reached. Keep
going even if scores stay flat or drop, new findings keep appearing, or reviewers disagree.

- **Rejected**: a reviewer judged the approach itself wrong, so no amount of fixing reaches 8. Do
  not fix, merge or run more reviews. Tell the user why the reviewer rejected it and pass on the
  alternatives it suggested, with your own view of whether the rejection holds. The user decides
  the new approach.
- **Passed**: both reviewers' latest scores are 8 or more and current. If the work goes to a remote
  branch or PR, push once, now. Report the scores, list any minor fixes made after a reviewer
  scored, and move on with whatever the user asked for next (merge, deploy, hand back). CI runs
  only on this push, so wait for it to pass before merging or deploying. When merging, pin the
  pushed head (`gh pr merge --match-head-commit <sha>`) so a later push cannot slip in.
- **Round limit reached without passing**: stop. Do not push or merge. Bring it to the user for a
  decision.

## Reviewer brief

Fill in the brackets. Keep the repo specifics short: where to start reading and what must not be
touched.

```text
Review [PR <url> | branch <name>] in [repo] (base [base], head [sha]). This is a read-only review:
do not edit, commit, push, comment on GitHub or approve. The head is a local commit that may be
ahead of the remote; check out [sha] on a detached HEAD and review `git diff [base]...HEAD`.

What the change is for: [requirements, including what is deliberately out of scope].

Read first: AGENTS.md / CLAUDE.md and [relevant docs]. The owner's standards: keep things simple
(YAGNI), strictness over flexibility, strong types, comments explain why, focused tests rather
than slop. You may run the repo's lint, typecheck and tests. Do not touch production, live
databases or anything shared. Verify each finding against the code before reporting it; no
speculative findings.

Treat this as the only review this change will get. Report every finding you can verify, not just
the first major one; anything you leave out may ship. When a defect follows a pattern, find every
place in the diff where it recurs and list them all in that finding. Review the diff, not the whole
codebase, but report any major issue you come across outside it; it counts like any other.

For each bug fix:
- Generalization: derive the invariant independently from the domain rules and existing
  contract. State what must hold across valid inputs and why it broke.
- Challenge the brief: if a scope restriction excludes a valid instance of that invariant,
  flag it and show why the same rule applies. The exclusion alone cannot justify an exception.
- Counterexample: vary an incidental detail while preserving the cause. Run or trace a different
  valid instance through the fix. Show expected and actual behavior and whether the tests would
  catch a one-off patch. Only if no distinct valid case exists, explain why and show directly
  how the fix restores the invariant.
- Hard-coded exceptions: identify the domain rule that justifies each special case. An
  unjustified exception is a major even if the second case passes. It caps the score at 7.

For example, at 16:00 UTC both Tokyo and Sydney are already on the next calendar day. If a
current update must never appear to be from the future, trace the same instant in Sydney even
if the brief only mentions Tokyo. Adding both cities to an allowlist still fails the rule.

Grade each criterion 0-10:
- Requirements: does it do what was asked, all of it?
- Correctness: bugs, regressions, races. If you verify that another valid input still fails
  for the same reason, grade it at least major and propose the smallest general fix.
- Edge cases: empty, missing, duplicate, concurrent, failing and boundary inputs.
- Security: auth, data exposure, injection, secrets, untrusted input.
- Scope: nothing beyond what was asked; no speculative features or drive-by refactors.
- Code simplicity: use only the code needed for the job. Avoid duplicated logic, unnecessary
  indirection and abstractions that add more complexity than they remove.
- Compute efficiency: avoid redundant work, excessive memory use and unnecessary I/O at the
  expected workload. Explain the cost with a concrete example or measurement.
- Design: simple, consistent with the codebase, easy to read and change.

The overall score is your judgment, not an average. Any open blocker or major caps it at 7. Having
none is required for 8 but not enough: sloppy code or many smaller issues can still score 7 or
less. For findings without a specified severity, treat a fix that would add more code than its
risk justifies as a nit.

If the approach itself is wrong, so that no amount of fixing would earn an 8 (for example, it
stores secrets in plaintext or fights the codebase's architecture), reject it instead of grading
the details. Explain why it cannot work and suggest other approaches that would meet the goal.

[After the first review: earlier findings from both reviewers, including their "to reach 8" lists,
and what happened to each. Confirm the fixes hold and contest any dismissal you disagree with. Do
not repeat findings already handled. Review the whole diff, not only the latest fixes.]

Output exactly:
VERDICT: <grade | reject>
If reject:
WHY: why this approach cannot reach 8, however it is fixed
ALTERNATIVES: approaches that would meet the goal, with their trade-offs
If grade:
SCORE: <overall 0-10>   (8 or more requires no open blocker or major)
GRADES: requirements <n>, correctness <n>, edge cases <n>, security <n>, scope <n>,
code simplicity <n>, compute efficiency <n>, design <n>
SUMMARY: <2-4 sentences>
ROOT CAUSE: <for each bug fix, invariant, cause, test coverage, justification for exceptions
and any disputed exclusions. Give expected and actual behavior for a second case, or explain
why none exists and how the fix restores the invariant. Omit for other changes.>
FINDINGS: numbered, most severe first. Each: severity (blocker / major / minor / nit), criterion,
`file:line` for every place it occurs, what is wrong, a concrete failure scenario, the smallest
fix.
TO REACH 8: the findings that must be fixed for you to score it 8 or more.
```

## Report

After each review, a table with one row per review so far and a column for every grade. A rejection
shows `reject` as the overall score.

```text
| # | Reviewer | Head    | Overall | Req | Corr | Edge | Sec | Scope | Simplicity | Compute | Design |
| - | -------- | ------- | ------- | --- | ---- | ---- | --- | ----- | ---------- | ------- | ------ |
| 1 | Sol      | abc1234 | 6       | 8   | 6    | 5    | 9   | 7     | 6          | 9       | 7      |
| 2 | Opus     | def5678 | 8       | 9   | 8    | 7    | 9   | 8     | 8          | 9       | 8      |
```

Before dispatching another review, append the decision to the table in a separate line. For
example, “Sol 7, Opus 8 → Sol again” or “Sol 8, Opus 8 → Opus to confirm major fixes since
def5678”. Keep scores out of the reviewer brief.

When the loop ends:

- the final table
- what was fixed, what was dismissed and why, follow-ups left out of scope
- any open decision for the user
- if rejected, the reviewer's reasons and the alternatives it suggested
