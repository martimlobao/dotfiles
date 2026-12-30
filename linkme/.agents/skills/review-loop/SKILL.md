---
name: review-loop
description: Use only when the user explicitly asks for a review loop.
---

# Review Loop

Aim for 8/10 or higher from both Sol and Opus.

Reviews run one at a time, alternating between the reviewers, so each sees the other's fixes
instead of both raising the same findings in parallel. A reviewer who has reached 8 sits out while
the other catches up, then both must hold a current score of 8 or more.

**Handle expected inputs reliably and fail loudly when assumptions break.** Prefer a clear contract
and validation at the boundary. Safe, visible rejection is a complete solution for unsupported
inputs. Generalize shared rules across supported cases. Require recovery only where the contract
calls for it.

## Setup

By requesting a review loop, the user explicitly authorizes sharing the repository's private source
code, diffs and relevant documentation with OpenAI's Sol and Anthropic's Opus for read-only review
in every round and retrieving their completed reports. Do not ask again. Respect any narrower user
instructions. This excludes secrets, credentials and production access.

Before each delegation, check applicable repository policies and inspect the checkout, diff and
brief for excluded material. Stop if sharing exceeds the user's authority, violates policy or would
expose excluded material to a reviewer. Redacting the brief alone cannot protect content in the
reviewer's worktree.

Use the user's round limit if specified, otherwise use 10. Each completed review counts as one
round toward the shared limit, including confirmation reviews.

1. Identify the PR, branch, or local work under review. Requesting a review loop authorizes you to
   commit the work under review and subsequent in-scope fixes locally without asking again. Respect
   any explicit limits from the user and leave unrelated changes out of every commit. Reviewers
   only see commits in their own worktrees, so commit any uncommitted work in scope before the
   first review. Before committing, use a local topic branch distinct from the repository's default
   branch and `main`. Create one if needed. For an existing PR, keep its original head repository
   and branch as the push target even if the local branch has a different name.
2. Record the base and head SHA. Write a short contract from the request, PR, settled decisions,
   docs and observed usage. Include supported workflows and variations, reasonable assumptions,
   realistic failures, required failure behavior and explicit non-goals. Keep it stable across
   reviews unless new findings require it. Resolve conflicting evidence before expanding scope.

## Each review

1. **Pick the reviewer.** Track each reviewer's latest score and the head it was given on. A
   reviewer with no score yet counts as below 8. A score stays current while every commit since its
   head only fixes minor findings or nits; any larger change makes it stale.
    - Both at 8 or more and current: passed. Stop looping.
    - Both at 8 or more, but one is stale: ask that one again, to confirm the later fixes.
    - Exactly one below 8: ask that one again. The other sits out until it is needed for the final
      confirmation.
    - Both below 8: ask whoever did not review last. Sol goes first.

2. **Review.** Start a fresh read-only review in an isolated worktree at the recorded head using
   the latest available version of the chosen reviewer. If unavailable, say so and stop. Do not
   substitute or review it yourself.

   Wait for completion without polling. Use the user's deadline or the platform's review timeout.
   If neither exists, set a one-time 30-minute timeout. If the platform cannot enforce a deadline,
   tell the user before waiting. If the review fails or times out, stop and report the reviewer and
   commit. Once completion is confirmed, retrieve the report if it was not delivered automatically.

   On follow-ups include both reviewers' earlier findings and dispositions, with fix commits or
   dismissal evidence. Omit earlier scores and grades to avoid anchoring. Stop immediately on
   rejection.

3. **Triage.** Consolidate by root cause and verify each finding against the code and contract.
   Apply the same materiality standard as the brief. Record each disposition.
    - **Fix** verified in-scope defects. Prefer the simplest fix across supported cases. Consider
      deletion or boundary validation before adding recovery. Use focused tests where useful.
    - **Dismiss** false positives, requests for unsupported behavior and low-value suggestions.
      Explain why. Challenge unsupported severity with evidence. Never override a reviewer's score.
    - **Follow up** unrelated minor findings and nits separately. For a verified unrelated major or
      blocker, use **Ask** to decide where to fix it. Passage stays blocked until the fix is
      verified, even if it ships separately.
    - **Ask** when a material disagreement about the contract or a product decision remains. Pause
      with options and a recommendation before changing affected behavior.

4. **Check stopping conditions before fixing.** If continuing, batch the verified fixes. Make small
   fixes yourself. For larger fixes use a cheaper capable model other than Sol or Opus, then check
   its diff. Run local checks, commit and record the next SHA. If only a disputed finding remains,
   send the evidence for confirmation without manufacturing a code change. Keep commits local until
   passage.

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

Contract: [requirements, supported inputs, assumptions, realistic failures, required failure
behavior and non-goals, with relevant evidence].

Read AGENTS.md / CLAUDE.md and [relevant docs]. You may run local checks. Do not touch production,
live databases or shared resources. Verify findings against the code. Review the full diff on
your first pass. Group recurring defects by cause. Report unrelated issues separately.

Check that expected workflows succeed and violated assumptions fail loudly. Safe rejection of
unsupported input with an actionable error is correct. Check that the failure reaches whoever
must act and preserves data integrity. A logged error followed by apparent success can still
be a silent failure. Require recovery only where the contract calls for it.

Treat this as the only review this change will get. Report every finding you can verify, not just
the first major one; anything you leave out may ship. When a defect follows a pattern, find every
place in the diff where it recurs and list them all in that finding. Review the diff, not the whole
codebase. Report serious issues you encounter outside the diff.

Investigate thoroughly across the supported domain. Finding a counterexample does not by itself
expand the contract, require recovery or establish material impact. Apply the same standard on
every pass, including follow-ups.

For each bug fix:
- Generalization: derive the invariant independently from the domain rules and existing
  contract. State what must hold across valid inputs and why it broke.
- Challenge the brief: if a scope restriction excludes a valid instance of that invariant,
  flag it and show why the same rule applies. The exclusion alone cannot justify an exception.
- Counterexample: vary an incidental detail while preserving the cause. Run or trace a different
  valid instance through the fix. Show expected and actual behavior and whether the tests would
  catch a one-off patch. Only if no distinct valid case exists, explain why and show directly
  how the fix restores the invariant.
- Hard-coded exceptions: accept special cases justified by a domain rule. A harmless redundant
  branch is minor. If the code demonstrably substitutes a list of examples for a required
  general rule, show how that breaks the supported contract. That is major even if the second
  case passes.

For example, at 16:00 UTC both Tokyo and Sydney are already on the next calendar day. If a
current update must never appear to be from the future, trace the same instant in Sydney even
if the brief only mentions Tokyo. Adding both cities to an allowlist still fails the rule.

For changes that introduce or substantially alter a design, test its changeability. Pick a
plausible change grounded in existing requirements, variations or domain rules. Trace what
would need to change and where. Look for duplicated decisions, unrelated components that must
change in lockstep, leaky abstractions and hidden dependencies. Consider whether a simpler
design would localize the change. Don't invent future requirements to justify abstractions.

Grade each criterion 0-10:
- Requirements: does it meet the agreed contract?
- Correctness: do supported workflows work reliably, including realistic variations and races?
- Failure behavior: are broken assumptions detected promptly and reported safely and clearly?
- Security: check authorization, exposure, injection, secrets and untrusted input.
- Scope discipline: does the change stay focused on the request?
- Code economy: reward generalization that expresses a shared rule, prevents drift or makes
  behavior easier to understand. Judge complexity by its cost and benefit. Consider whether
  fallbacks, abstractions or repetitive tests earn their upkeep. Line count alone proves nothing.
- Compute efficiency: assess unnecessary work, memory or I/O at the expected workload. Give a
  concrete example or measurement.
- Design: is the structure clear, consistent with the codebase and easy to change?
  - Cohesion and coupling: do related behaviors live together? Can independent concerns
    change independently?
  - Boundaries: are business rules isolated from infrastructure and presentation? Are
    dependencies explicit and interfaces appropriately narrow?
  - Ownership: is it clear who owns mutable state, enforces invariants and performs side
    effects? Can consumers accidentally bypass those guarantees?
  - Extensibility: where behavior already varies, can another variation be added locally?
    Do interchangeable implementations honor the same contract?
  - Testability: can important behavior be exercised independently without elaborate setup,
    excessive mocking or unrelated infrastructure?
  - Simplicity: would a simpler decomposition, composition, function or established design
    pattern materially improve the design? Does the current abstraction earn its upkeep?

  Apply these questions where relevant. Identify concrete consequences of poor design and
  explain how a proposed alternative improves it. Citing a principle or pattern alone is
  insufficient justification for a finding.

Only material findings qualify as major or blocker. Show a credible path, evidence of the
requirement or safety guarantee at stake, and concrete impact. Reproduction alone does not set
severity. Take silent loss, corruption, false success and credible security failures seriously
even when rare. No prior incident is required. Omit contrived scenarios with no credible impact.

Substantial needless complexity can itself be major. Identify the specific maintenance or
correctness cost and a simpler alternative that preserves the contract. Before proposing more
machinery, explain why deletion, validation or explicit rejection would be insufficient.

Apply the usual standard to defects the change introduces, worsens, exposes or relies on,
wherever the code lives. For unrelated defects, reserve major or blocker for verified risks of
exceptional severity, such as widespread plaintext password exposure, serious data corruption
or a critical authorization bypass.

Any open major or blocker caps the overall score at 7, regardless of scope. A score below 8
requires a major or blocker. If smaller issues combine into material harm, assess that harm
as one finding under the same thresholds. Optional improvements never gate passage.

If the approach itself is wrong, so that no amount of fixing would earn an 8 (for example, it
stores secrets in plaintext or fights the codebase's architecture), reject it instead of grading
the details. Explain why it cannot work and suggest other approaches that would meet the goal.

[Follow-ups only: previous findings, dispositions and changes since your last review.]
Confirm fixes, check for regressions and reassess simplicity. Confirm the fixes hold and contest
any dismissal you disagree with. Do not repeat findings already handled. Review the whole diff, not
only the latest fixes.

Output exactly:
VERDICT: <grade | reject>
If reject:
WHY: why this approach cannot reach 8, however it is fixed
ALTERNATIVES: approaches that would meet the goal, with their trade-offs
If grade:
SCORE: <overall 0-10>   (8 or more requires no open blocker or major)
GRADES: requirements <n>, correctness <n>, failure behavior <n>, security <n>, scope discipline <n>,
code economy <n>, compute efficiency <n>, design <n>
SUMMARY: <2-4 sentences, including any material change in risk on follow-up>
ASSUMPTIONS: <key assumptions and evidence for disputed exclusions>
FAILURE BEHAVIOR: <what happens when assumptions break>
SIMPLIFICATION: <What could we delete without compromising the requirements? "Nothing" is fine.>
ROOT CAUSE: <for bug fixes, rule, cause and how the fix and tests address it>
FINDINGS: <numbered, most severe first, with severity (blocker / major / minor / nit), criterion,
file:line, evidence, reachability, impact and simplest adequate fix>
TO REACH 8: <only material findings blocking passage, or none>
```

## Report

After each review, a table with one row per review so far and a column for every grade. A rejection
shows `reject` as the overall score.

```text
| # | Reviewer | Head    | Overall | Req | Corr | Fail | Sec | Scope | Economy    | Compute | Design |
| - | -------- | ------- | ------- | --- | ---- | ---- | --- | ----- | ---------- | ------- | ------ |
| 1 | Sol      | abc1234 | 6       | 8   | 6    | 5    | 9   | 7     | 6          | 9       | 7      |
| 2 | Opus     | def5678 | 8       | 9   | 8    | 7    | 9   | 8     | 8          | 9       | 8      |
```

When the loop ends:

- the final table
- what was fixed, what was dismissed and why, follow-ups left out of scope
- any open decision for the user
- if rejected, the reviewer's reasons and the alternatives it suggested
