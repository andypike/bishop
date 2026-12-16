---
name: ticket-workflow
description: End-to-end ticket workflow for any supported tech stack (Ruby on Rails today) — read a Linear ticket, investigate the codebase, clarify the approach with the user before writing code, implement in small reviewed TDD batches, then run the stack's quality gate (tests, linters, mutation testing, style guide, code review) and a correctness-vs-ticket check before calling it done. Use when the user gives a Linear ticket reference (e.g. "let's work on ENG-1234", "pick up ENG-1234") or asks to start/implement a ticket.
---

# Ticket Workflow

A staged workflow for taking a Linear ticket from "assigned" to "implemented, verified, and documented." In interactive mode it pauses at several gates for the developer; in auto mode it runs unattended and stops only where `references/escalation.md` says to (see [Modes](#modes)). Follow the phases in order; don't skip ahead.

Reference files this workflow depends on, kept in this plugin so they're consistent across every project:

- [`references/stack-selection.md`](../../references/stack-selection.md) — how the ticket's tech stack is chosen, at the start of Phase 2. Everything stack-specific comes from that stack's folder, `stacks/<stack>/`:
  - `stacks/<stack>/style-guide.md` — what good code looks like here. Applies in Phase 5 (implementation) and Phase 6 (quality gate).
  - `stacks/<stack>/quality-gates.md`, with the generic [`references/quality-gates.md`](../../references/quality-gates.md) — how the gate is judged (baseline vs after), then the exact commands and how each tool is interpreted. Read both before running any check.
  - `stacks/<stack>/environment.md` — where and how every command runs. Read this before running anything at all, including the baseline capture.
- [`references/git.md`](../../references/git.md) — epic and ticket branches, per-slice commits, pushing, and opening the PR. Read this before Phase 5 — nothing gets written until the branch is settled.
- [`references/architecture.md`](../../references/architecture.md) — what the feature's architecture document settles, and how a ticket raises a change to it. Read this in Phase 1 when the ticket links to one.
- [`references/screenshots.md`](../../references/screenshots.md) — before and after screenshots of the UI the ticket changes, for the PR and the final comment. Read this in Phase 2 when the stack has a **Screenshots** section; the capture commands are in the stack's `environment.md`.
- [`references/design.md`](../../references/design.md) — how the ticket follows its designs, and the design check at the end of Phase 6. Read this in Phase 2 when the ticket links to designs or is likely to touch the UI.
- [`references/web-guidance.md`](../../references/web-guidance.md) — looking up how the web platform does a piece of UI today, with the `modern-web-guidance` skill, before planning and building it. Read this in Phase 2 when the stack has a **Web guidance** section.

## Modes

- **Interactive** (default) — a developer is in the session, and every gate below pauses for them.
- **Auto** — started headless by the orchestrator, which passes `mode: auto`, the ticket ID, its **stack**, the worktree path (already on the ticket branch, cut from the epic), and a **state directory** for files that must outlive this run. Nobody is in the session to answer, so each gate becomes either a logged assumption or **parking** the ticket. Read [`references/agent-status.md`](../../references/agent-status.md) and [`references/escalation.md`](../../references/escalation.md) before Phase 1. Each phase below says what changes under **Auto mode**; where it says nothing, the phase runs as written.

In auto mode, **stay in the worktree** for the whole run: never change directory out of it, not even into the state directory. Give state-directory files (`progress.md`, `pr-body.md`, …) their absolute paths. Workers' `git push`, `git merge` and `gh` work only from the worktree (see "Pushing" in `references/git.md`).

In auto mode, create a Linear document only when the ticket asks for one as a deliverable, and say in the final comment which documents you created. Never edit an existing document — the feature document belongs to the orchestrator, the architecture document to the developer (see `references/architecture.md`). Reading any document is fine.

### Progress log

In auto mode, keep `<state dir>/progress.md` up to date so the developer can see where you are at any moment (`bin/agent-status` shows each ticket's latest line). Append one line **as each step begins or ends**, with a single shell command:

```bash
echo "$(date +%H:%M) · Phase 5 · slice 3/7 CSV export of prices · green" >> <state dir>/progress.md
```

Each line is the time, the phase, then what's happening, separated by ` · `. Append only; never rewrite earlier lines. Log:

- **Each phase as it starts**: `Phase 2 · Investigation · started`.
- **Baseline**: when it starts and when it's done.
- **Each slice** in Phase 5: started (its number out of the total, and its name), red, green, committed.
- **Each quality gate check** in Phase 6, before it runs and with its result: `Phase 6 · <check> · running`, then its result, e.g. `Phase 6 · Evilution · 94% (3 survivors)`. Log a retry as `Phase 6 · retry 1/2`.
- **The design check** at the end of Phase 6: running, then its result, e.g. `Phase 6 · design check · 4 clear, 1 to decide`, or `· matches`, or `· skipped: <reason>`. Log a fix round as `Phase 6 · design check · round 1/2`.
- **The correctness check** in Phase 7: running, then its result.
- **Screenshots**, before and after: running, then the result for each target, e.g. `Phase 6 · screenshots after · browser 4 images`, or `· browser skipped: <reason>`.
- **Every exit**: `Parked · agent:needs-input · <the question, in a few words>`, or `PR opened · <PR URL>`.

Log before any command that could run for minutes, so the line's age shows how long it has been running.

### Resuming in auto mode

The orchestrator resumes a parked worker once its label is `agent:plan-approved` or `agent:answered`. If your PR is already open, `agent:answered` means review feedback: follow "Addressing review feedback" below instead. Otherwise, read every comment since your most recent agent parking comment — they are the developer's binding response — then continue from where you parked. If you start without your earlier context (a fresh session rather than a resumed one), rebuild it first from the ticket's agent comments (plan, decisions, assumptions), the branch's commits, and the state directory.

### Resolving merge conflicts

The orchestrator also resumes a worker after its PR is open, when another ticket merged first and the PR now conflicts with the epic. The resume prompt says so; the label is `agent:working` again. The plan, the code, and the reviewed PR stay as they are — this run only makes the PR mergeable:

1. Log `Merge conflicts · started`. Bring the epic in, per "Bringing in the epic" in `references/git.md`.
2. Resolve each conflicted file so **both** tickets' behaviour survives: read the other ticket's changes (`git log origin/<epic-branch> -- <file>` names the commit and ticket) and the architecture document, then combine them. Never just take one side, and never delete the other ticket's code or tests.
3. If a conflict can't be resolved that way, park per trigger 10 in `references/escalation.md`.
4. Complete the merge, then run the full test suite and the Phase 6 checks for the files the resolution touched. Fix failures Phase 5 style; after two attempts, trigger 10 again.
5. Push the ticket branch, post the comment below, log `Merge conflicts · resolved`, and swap back to `agent:pr-open`. Don't edit the PR body: the comment is the record.

```markdown
**🤖 Agent — Merge conflicts resolved**

<epic branch> had moved on since this PR opened (<other ticket IDs>), and the PR no longer merged. Merged it into this branch.

- `<file>` — <how the two changes were combined>

Tests: <examples, pass/fail>. Re-ran <checks> on the resolved files: <results>.
```

### Addressing review feedback

The orchestrator also resumes a worker after its PR is open when the developer asks for changes: they leave review comments on the PR or the ticket, then swap `agent:pr-open` to `agent:answered`. The resume prompt says so and points at `review-feedback.md` in the state directory, which the orchestrator fills with the PR's reviews, conversation and inline comments, and failing checks. The plan stays approved, and this run changes only what the feedback asks for:

1. Log `Review feedback · started`, and swap the label to `agent:working`.
2. Read `review-feedback.md` and every Linear comment since your last agent comment. Treat both as binding, like any developer response. If an item is ambiguous, contradicts an agreed decision, or would widen the ticket's scope, park per `references/escalation.md` rather than guess.
3. Bring the epic in first, per "Bringing in the epic" in `references/git.md`, so fixes are made against current code.
4. **Failing checks**: read the failure with `gh pr checks <ticket branch> --repo <owner/repo>`, then `gh run view <run ID> --repo <owner/repo> --log-failed`. Reproduce it locally through the stack's prefix before changing anything. CI's environment can differ from yours (database config, environment variables, missing services), so find the difference rather than skipping the test.
5. Make each change Phase 5 style, with a test first where behaviour changes, and commit each item separately as `<TICKET-ID>: <what the review asked for>`.
6. Run the full test suite, plus the Phase 6 checks for the files you touched. Fix failures Phase 5 style; after two attempts, park with `agent:gate-failed`.
7. If the change alters what a screenshot shows, retake the after screenshots, run the design check again if the ticket has designs (a reviewer's own request that departs from the design counts as accepted), and replace the images in the PR body with `gh pr edit`. Otherwise leave the PR body alone.
8. Push the ticket branch. Post the comment below on the PR with `gh pr comment <ticket branch> --repo <owner/repo> --body-file <file>`, and the same text on the Linear ticket.
9. Log `Review feedback · addressed`, and swap the label to `agent:pr-open`.

```markdown
**🤖 Agent — Review feedback addressed**

- **<reviewer's point, in a few words>** (<file:line, or "review">) — <what changed>, in `<commit>`.
- **Failing check: <check name>** — <the cause, and the difference between CI and local> — fixed in `<commit>`.
- **Not changed: <point>** — <why, e.g. it conflicts with the approved plan>. <What the developer needs to decide.>

Tests: <examples, pass/fail>. Re-ran <checks> on the changed files: <results>.
```

## Phase 1 — Ticket intake

Fetch the ticket via whatever Linear MCP tools are available in this session (search/get issue by identifier). Pull title, description, acceptance criteria, **status**, and existing comments. If the ticket reference is ambiguous or not found, ask rather than guessing which ticket was meant.

If the ticket links to a feature document (tickets created by the `feature-planning` skill do), read it too — it holds the wider feature context and cross-ticket decisions. Treat it as background: this ticket's own description, acceptance criteria, and comments define the scope.

If the ticket's project is a **BAU project** (`BAU` as a whole word in its name), it has a BAU document instead, with no architecture document: read it for the project's stacks and its open batch, whose epic branch this ticket builds on (see "BAU projects" in `references/git.md`).

If it links to an architecture document, read that as well. It isn't background: it's the shared design every ticket in the feature builds against — the data model, component names and layers, and which ticket introduces each — so tickets worked in parallel fit together. Note the components this ticket introduces and the ones it uses from other tickets. When the ticket is blocked by a ticket in another stack (an app ticket calling an endpoint a backend ticket introduced), also read that ticket's final comment: the endpoint as it was built, and any approved change to the API contract.

**Check the status before going further.** A status of **Rejected** means the ticket was already implemented once and then failed QA or client review — it's a rework, not a fresh build:

- Read the comments for the rejection reasons. There may be several rounds if the ticket has been rejected more than once; treat every still-outstanding reason as in scope, not just the most recent one.
- Rejection feedback can legitimately change the original scope — new or revised requirements, not only bug fixes. Where feedback and the original description conflict, the feedback wins; note that explicitly in the Phase 3 decision log.
- Work out what's already built versus what the rejections ask for. The job from here is that delta, not a re-implementation of the whole ticket.
- The original work has most likely already been merged into a feature or root branch (that's how someone came to be testing it), so the rework gets a **new** branch — `<TICKET-ID>_feedback_<summary>`, never the original ticket branch. See `references/git.md`.

Carry the rejection reasons forward: they're part of what Phase 7 checks correctness against, and Phase 8 should record which rejections were addressed.

For any other status, continue with the phases below as written.

**Auto mode:** the ticket ID comes from the orchestrator, so there's no ambiguity to ask about; if the ticket can't be fetched, stop and report the error — the orchestrator handles it. For a Rejected ticket, the rejection reasons are the comments the developer added before marking it `agent:claimable`, and the orchestrator has already put the worktree on the `_feedback_` branch.

## Phase 2 — Investigation

**Choose the stack first**, per `references/stack-selection.md`: announce it in one line and carry on, unless the ticket belongs to a different stack's repo. Then read the stack's files before anything else in this phase.

Read-only exploration of the target codebase:

- Find the files, models, controllers, and existing tests relevant to the ticket.
- Identify existing patterns worth reusing (don't propose new abstractions where a suitable one already exists).
- Note which parts of the style guide are most relevant to this change.
- **Tool detection**: check which of the stack's tools are configured, per "Tool detection" in the stack's `quality-gates.md`. If something's missing, flag it and ask before adding it as a dev dependency.
- **Environment detection**: work out where and how commands run, per the stack's `environment.md` (for Rails: the compose file, the Compose CLI, and the app service). Every command from here on — baseline capture included — runs that way.
- **States**: for a ticket that touches the UI, list every state it builds or changes and how each can be captured, per "States and accounts" in `references/screenshots.md`. One that can't be is a question in the plan.
- **Screenshots**: if the stack has a Screenshots section and the ticket looks likely to touch its UI paths, run the readiness check for each target that isn't opted out, and ask once about any that isn't ready (set it up now, exempt it for this ticket for one of the reasons in "Exemptions", or opt out for this repo), per `references/screenshots.md`. Screenshots are mandatory for UI changes: a target can only be left out with an agreed reason.
- **Designs**: if the ticket is likely to touch the UI, work out which row of "When it applies" in `references/design.md` it's in. If it has designs, read their exact values and match each component to the code, per "Reading the design" there. Then list every image, logo and icon they show, find each in the repo or download it, per "Assets" in `references/design.md`, and compare the designs' width with the screenshots', per "Screen width" in `references/screenshots.md`.
- **Web guidance**: if the stack has a Web guidance section and the ticket looks likely to touch its web paths, check the `modern-web-guidance` skill is available, and note the project's Baseline target (its `.mwgrc`, or Widely available), per `references/web-guidance.md`. If the skill isn't available, carry on without it and say so in the plan.

**As soon as investigation is far enough along to know what to run, kick off baseline metric capture in the background** (every check in the stack's table except mutation testing — commands in the stack's `quality-gates.md`). These can be slow; don't block the conversation on them. Mutation testing is *not* run here — there's no diff yet to mutate against.

**Auto mode:**

- The stack comes from your prompt; don't choose it again. Do check the repo matches it, per `references/stack-selection.md`, and park with `agent:needs-input` if it doesn't.
- Run every command the way your prompt and the stack's `environment.md` say for workers (for Rails: through the worker prefix, never `exec` into the shared service).
- Preflight guarantees the quality tools are installed, except any your prompt says the developer skipped for this project: leave those out and report them as skipped in the baseline and the PR. If another tool is missing anyway, park with `agent:needs-input` rather than adding it.
- Screenshot targets come from your prompt, each ready or `not ready: <reason>`. Never set a target up or change the opt-out file. A target that isn't ready goes in the plan as a question (fix it before implementation, or exempt it for a reason in "Exemptions" in `references/screenshots.md`); don't decide to skip it yourself.
- The worker exits when it parks at the plan gate, so the baseline must outlive this run: let it finish before parking, and write its results to `<state dir>/baseline.md`. Run it in the foreground, per "Knowing a run has finished" in `references/quality-gates.md`.

## Phase 3 — Clarification Q&A

Work through logic gaps, technical architecture, and order of operations with the user until both of you are confident in the approach. Ask short, specific questions — don't dump a wall of questions at once. Cover:

- Ambiguous or missing requirements in the ticket.
- Architectural choices (where new code lives, what patterns to follow). Where the architecture document settles one, follow it — the plan uses its names and layers. If the ticket can't be built as it says, raise that here rather than designing around it (see "Changing it" in `references/architecture.md`).
- Order of operations / sequencing, if the ticket has multiple moving parts.

Keep a running **decision log**: a short bullet list of what was decided and why, including any explicit scope calls ("X is out of scope for this ticket"). Its first line is the stack.

If the plan touches the stack's UI paths, the plan includes a **Screenshots** section: the journey, its data, the targets, and any exemption with its reason, per "The journey, in the plan" in `references/screenshots.md`. It's agreed at this gate with the rest of the plan.

If the ticket has designs, the plan has a **Design** section, per "In the plan" in `references/design.md`: the components, their values, states, order, motion and assets. Anything the build would leave out, add or do differently from the design is a question, never an assumption. So is a UI ticket with no design, unless the project has none. An asset that can't be had is a question, never an assumption (see "When an asset can't be had" in `references/design.md`).

If the plan touches the stack's web paths, search the web guidance for each piece of UI it builds, and have the plan name the platform feature each one uses and the Baseline target it works to, per "When it's used" in `references/web-guidance.md`. A polyfill or other new dependency a guide suggests is part of the plan, or it isn't added.

**Gate**: don't move to Phase 4 until the user explicitly confirms the plan. Baseline metrics keep running in the background during this phase.

**Auto mode:** there's no Q&A. Draft the plan from the investigation: put every question you would have asked under **Questions**, each with options and a recommendation, and every judgement call under **Assumptions**. The **Approach** names the architecture components the ticket introduces or uses; any departure from the architecture document goes under **Questions**, never under Assumptions. Once the baseline is saved, park with the plan-for-approval comment from `references/escalation.md` and `agent:awaiting-approval`. The gate clears when the developer swaps the label to `agent:plan-approved`.

## Phase 4 — Post decisions to Linear

Post the decision log as a comment on the ticket, so the ticket becomes the full record of what was decided, not just what was originally asked for.

Collect the baseline results (should be done or close to it by now) for comparison in Phase 6.

**Auto mode:** the plan comment already carries the decision log. On resume:

- **`agent:plan-approved`** — apply any amending comments to the decision log. If they changed anything, post a `**🤖 Agent — Final plan**` comment listing just the changes. Load the baseline from `<state dir>/baseline.md`, swap to `agent:working`, and continue to Phase 5.
- **`agent:answered`** — the developer wants a revised plan: revise it, post a new plan-for-approval comment, and park again.

## Phase 5 — TDD implementation, small batches

**Before anything else in this phase** — not even a test file — settle the branch per `references/git.md`: check the current branch matches `<TICKET-ID>_*` (or `<TICKET-ID>_feedback_*` for a rejected ticket); if not, gate on whether to create it now (off an up-to-date root branch).

**Before the first slice**, if the plan has a Screenshots section, take the **before** screenshots of the branch as it stands, per `references/screenshots.md` and the stack's `environment.md`, on every target the plan didn't exempt. Steps the base can't reach yet are recorded as new. If a capture fails, stop here, before any change: in interactive mode, show the developer the failure and wait for a fix or an agreed exemption; in auto mode, park (trigger 11 in `references/escalation.md`). Skip this when resuming mid-implementation, unless the before capture is what you parked on.

This is the core loop, and it must stay small-batch — **never write the whole test suite up front**. For each slice:

1. Pick the smallest next slice of behavior (one method, one branch, one scenario — not "the whole feature").
2. Write failing test(s) for *only* that slice, following the Testing section of the style guide.
3. **Gate**: present the test(s) to the user for review before implementing anything. Wait for approval or feedback.
4. Implement the minimal code to make those tests pass — simplest correct implementation, not the final polished version. Follow the stack's style guide. For UI with a design, use the values in `design-spec.md`, and go back to the design for any it doesn't have rather than estimating. Before writing new HTML, CSS or browser JavaScript in the stack's web paths, retrieve its web guidance and follow it, per `references/web-guidance.md`.
5. **Gate**: present the implementation for review.
6. **Gate**: ask whether to commit this slice. If approved, re-check the branch (per `git.md`) and commit with a short, specific message.
7. Repeat from step 1 until the ticket's behavior is covered.

If the user's review feedback implies a style guide gap (something they correct that isn't written down), suggest adding it to the stack's style guide — that's how review burden goes down over time.

Only after this loop is quality-gate work appropriate — don't run the linters, other baseline-compared checks, or mutation testing mid-loop; they're a Phase 6 concern.

**Auto mode:**

- **Branch**: the orchestrator created the worktree on the ticket branch, so only verify it — `git branch --show-current` matches the expected name. If it doesn't, park with `agent:needs-input`; never create or switch branches yourself.
- **Epic**: before the first slice, bring the latest epic into the branch per "Bringing in the epic" in `references/git.md`, and log `Phase 5 · epic merged · <short SHA>`. With no commits of its own yet, this is a fast-forward. Skip it when resuming after a park mid-implementation. If the merge stops for any reason, `git merge --abort` and park with `agent:needs-input`. Take the before screenshots after this merge, so they show the PR's base.
- **Slices** come from the approved plan, in order. Each slice runs steps 1, 2, 4 and 6 without the gates: write the failing test and watch it go red, implement until it's green, then commit (re-check the branch, stage only this slice's files).
- **Escalation**: check every slice against the triggers in `references/escalation.md`, and post the slice's assumptions before moving on.
- **Deployment tasks**: when a slice adds something that must run at deploy time (see "Deployment tasks" in the stack's `stack.md`; for Rails, a migration, a rake or data task, a new environment variable) — add it to `<state dir>/deployment-tasks.md` in that slice, following "Deployment tasks" in `references/ticket-template.md`. Keep the file even when it's empty: write `None` so the orchestrator can tell "nothing needed" from "not recorded".

## Phase 6 — Quality gate

Follow `references/quality-gates.md` and the stack's `quality-gates.md` exactly for commands and interpretation. In summary:

- Full test suite (must be green).
- Each baseline-compared check in the stack's table (for Rails: RuboCop, after its safe auto-fix, and RubyCritic): must not be worse than the baseline.
- Mutation testing (for Rails: Evilution), scoped to just the changed files/lines. No baseline comparison (nothing to mutate before the change existed) — judge survivors on their own merits.
- Invoke the `code-review-runner` agent (via the Agent tool) against the diff for reuse/simplification/efficiency findings — runs the `code-review` skill on Opus at high effort, rather than calling the skill directly in the main session.
- Style guide checklist: walk the diff against the stack's style guide.
- Shared component check, when the diff adds a component: search the codebase, and the architecture document's Component map, for one that already does the job. A near copy of an existing component, or styles repeated from one, is a finding: reuse or extend the existing one, unless the plan recorded why it's separate. "Out of scope" isn't a reason to leave a copy this ticket is adding. See "Shared components" in `references/architecture.md`.
- Web guidance check, when the diff touches the stack's web paths: its UI code uses the platform features the guides recommend, applies their fallbacks where the Baseline target needs them, and doesn't rebuild what the browser already does. A departure is a finding, per "When it's used" in `references/web-guidance.md`.
- Architecture check, when the ticket has an architecture document: the diff builds the components this ticket introduces with the document's names, layers and responsibilities, uses other tickets' components rather than re-creating them, and follows its shared-file conventions. A departure that wasn't approved is a finding.

**Gate**: report baseline-vs-after plus all findings to the user. If anything needs fixing, loop back into Phase 5 for that fix (small batch, reviewed), then re-run the affected checks — don't re-run everything from scratch unless the fix was broad.

**Once the gate is clean**, if the plan has a Screenshots section, take the **after** screenshots, per `references/screenshots.md`, and show them to the user. A failed capture on a target the plan didn't exempt stops the ticket, as for the before capture (trigger 11 in auto mode); the PR never opens with a failed capture in place of an image. If a later fix loops back through this phase, take them again.

**Then the design check**, if the ticket has designs: invoke the `design-checker` agent (via the Agent tool), per "The design check" in `references/design.md`. Fix clear differences, for up to two rounds. Any difference left stops the ticket until the developer or the designer accepts it or says what to do; in auto mode, park (trigger 13 in `references/escalation.md`). Don't start Phase 7 until every difference is fixed or accepted.

**Auto mode:** the gate is a hard stop, with no developer to decide which findings matter:

- **Code review findings**: verify each against the real source before acting. Fix the real ones; record inaccurate ones as rejected, with what you checked. A finding whose fix would change the approved plan is an escalation trigger, not a fix.
- **Mutation testing**: if your prompt says it's off for this ticket, don't run it, here or in any later re-run of these checks; report it as skipped, per `references/quality-gates.md`. Otherwise, kill each meaningful survivor with a test, and record equivalent mutants as such.
- The gate is **clean** as `references/quality-gates.md` defines it: every check that isn't skipped meets its "clean when" in the stack's table, and every valid finding and meaningful survivor is resolved.
- If it isn't clean, fix in Phase 5 style (test first where behaviour changes, commit), then re-run the affected checks. That's one retry. After **two** retries, if the gate still isn't clean, park with `agent:gate-failed` (see `references/escalation.md`).
- Keep every finding's outcome (fixed, added, rejected, already-approved) for Phase 8.

## Phase 7 — Correctness check

Invoke the `correctness-checker` agent (via the Agent tool) once the quality gate is clean. Give it, in the prompt:

- The full ticket (title, description, acceptance criteria, comments).
- The decision log from Phase 3, with any differences from the design accepted since.
- The architecture document, if the ticket has one.
- The diff (or list of changed files + base ref) for this ticket.

**Gate**: present its report to the user. If it finds gaps, loop back into Phase 5.

**Auto mode:** if it finds gaps, close them in Phase 5 style, re-run the affected Phase 6 checks, and run the correctness check again. If gaps remain after that one fix attempt, park with `agent:needs-input`, quoting the report.

## Phase 8 — Final Linear update

Post a final comment on the ticket — this is the permanent record of what shipped and what it took to get there, not just a "done" notice. Include:

- **What was implemented.** Brief.
- **Quality metrics before/after**: the lines in the stack's **Metrics** section (for Rails: tests, RuboCop, RubyCritic, mutation score), with any skipped tool marked as skipped. If Phase 6 ran more than once (a fix loop), report the final numbers, not the first pass.
- **Code review findings**, grouped by outcome, not just "see above" — the review is often where the real bugs surface, and that's easy to lose if it's not written down:
  - Fixed (what was wrong, in one line each).
  - Added — decisions made *during* review that expanded scope (e.g. a missing action the review exposed as necessary).
  - Rejected — findings checked and found inaccurate, with what was actually verified (a hallucinated claim caught by reading the real source is worth recording so the pattern is visible later).
  - Already-approved — anything the review flagged that was in fact a decision made earlier in the ticket; note this so the record doesn't look like a contradiction.
- **The correctness check's verdict** — including a second pass if the first one found gaps. A correctness check that finds nothing is worth stating explicitly ("no gaps found"), not omitting.
- **The design check's result** — that it matches, each accepted difference and who accepted it, and what was fixed during the check; or the skip line. Per "Showing the result" in `references/design.md`.
- **Architecture changes** — any approved departure from the architecture document, and whether the document has been updated. Omit when there were none.
- **Deployment tasks** — every command this ticket needs run at deploy time (anything beyond deploying the code, per the stack's `stack.md`), one per line, per "Deployment tasks" in `references/ticket-template.md`. "None" when there are none.
- **Screenshots** — the before and after table, with the images uploaded to Linear, and any skip lines, per "Uploading" in `references/screenshots.md`. Omit when the ticket had no Screenshots section.

Then **gate**: ask whether to push the branch and open the PR. If approved, follow the push and PR steps in `references/git.md`; otherwise both stay with the user.

If the ticket has deployment tasks and a feature document, offer to add them to its **Deployment tasks** section once the PR is merged. In a BAU project, they go in the Deployment tasks of the batch whose epic the branch was cut from, in its BAU document (see "BAU document" in `references/ticket-template.md`); a branch cut from the root branch has no batch, so they stay in the final comment.

**Auto mode:**

1. Check `<state dir>/deployment-tasks.md` against the diff, per "Deployment tasks" in the stack's `stack.md` (for Rails: every migration and new rake task in it is listed), and the file says `None` if there are none. Never edit the feature document — the orchestrator adds the list there when the PR merges.
2. Push the branch and open the PR against the epic branch, per "Pushing" and "Opening the PR" in `references/git.md`, attaching the screenshots. Every `git push` and `gh` command starts with `git` or `gh`, runs alone, and runs from the worktree: a `cd … &&` in front makes it run sandboxed, and `git -C` is denied. Absolute paths are for the files a command reads (`--body-file`, `--attach`), never for naming the repo. If a push is refused by a permission rule or the sandbox, follow the retry in "Pushing" before parking. The PR body carries the same record as the final comment, plus every assumption from the ticket.
3. Post the final comment under a `**🤖 Agent — Complete**` heading, with the PR link at the top.
4. Swap the label to `agent:pr-open` and exit. Linear moves the ticket to In Review when the PR opens.
