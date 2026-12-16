# Epic Review

Every ticket's PR is code reviewed on its own, but nothing reviews the epic as a whole: how tickets merged weeks apart fit together, code duplicated across them, and assumptions one ticket made that a later one broke. The epic review does that once a repo's epic is complete, before the client tests it.

A project spanning repos has an epic branch in each, one per stack, and each is complete once that stack's tickets have all merged — often well before the other stacks', since backend tickets finish before app tickets start. So a review covers one repo's epic, reviewed and fixed on its own, and a **cross-repo check** looks at how the repos fit together once they're all complete.

It's optional. The orchestrator offers it when a stack's tickets have all finished (step 8 of the orchestrate skill), and the developer can also ask for one at any time with `/bishop:orchestrate "<project>" review [<stack ID>]`. It runs in the orchestrator's session with the developer present. The loop may still be running for other stacks, but nothing changes the reviewed repo's epic while it runs: its stack has no tickets left.

It runs from the folder the orchestrator runs in, and every command names its repo, per "Repos" in `references/git.md`. Below, "each repo" means each repo being reviewed: the one repo offered, or, for `review` without a stack, each repo in the `Stacks:` line whose epic changed since its last review.

**BAU projects** review one batch at a time: the batch offered by step 8, or, for `review` run by hand, the open batch, falling back to the most recently finished one. Below, "the epic branch" means that batch's epic, and each batch's review is a separate line in the Reviews list.

**Two parts.** The **code review** reads the epic's whole diff. The **visual pass** ([`references/visual-pass.md`](visual-pass.md)) compares every screen the epic touches with its design, and looks for components built more than once. Both run by default, and the visual pass skips what doesn't apply: a repo with no UI changes, or screens in a project with no designs.

`/bishop:orchestrate "<project>" review [<stack ID>] design` runs the visual pass alone, for a project whose code has been reviewed, or whose designs matter most right now. Everything below applies to it except the code review and the cross-repo check.

## State

```
~/.bishop/projects/<project-slug>/
  worktrees/epic-review-<repo>/     each repo's review worktree, on its fix branch
  epic-review-<n>/                  one folder per review, numbered from 1
    findings.md                     every finding, its repo, and the developer's decision
    progress.md                     one line per step of the review, as for a ticket
  epic-review-<n>-<repo>/           one per repo with findings to fix: its fixer's state
    prompt.md                       the fixer's prompt
    run-<n>.json, run-<n>.stderr    the fixer's output
    pid                             the fixer's PID, while it runs
    baseline.md, summary.md         written by the fixer
    progress.md                     one line per step of the fixer
  epic-review-<n>-<repo>-visual/    one per repo with a visual pass (see references/visual-pass.md)
    prompt.md, run-<n>.json, pid    as for a fixer
    inventory.md                    every screen and state, its design, its image and the result
    media/after/, reports/          the images, and each design check's report
    visual.md                       the pass's findings
```

`<repo>` is the repo's name without its owner (`shop-app` for `acme/shop-app`).

`project.md` keeps a **Reviews** list: one line per review with its number, date, the repos it covered and the epic SHA it reviewed in each, whether it was `design` only, and the outcome (`in progress`, `declined`, `<n> fixed · <n> deferred`, or `fixes not pushed`). The orchestrator offers a repo's review only when its current epic SHA (`git -C <checkout> rev-parse origin/<epic branch>`) differs from the last one recorded for that repo (a `design` only review doesn't count, since the code wasn't reviewed), and no review of it is `in progress`. So a stack that finishes twice without new merges isn't asked twice, while one whose rework after a rejection has merged is.

## Offering it

Ask with `AskUserQuestion`, naming the stack, its epic branch, how many tickets merged into it, and whether it includes a visual pass:

- **Review the epic** — add the review to the Reviews list as `in progress`, then run it, as below.
- **Not now** — record `declined` for that repo, at its current epic SHA, in the Reviews list and end.

## 1. Set up

A review run with `review` rather than offered goes on the Reviews list as `in progress` first, as an accepted offer does. Then, for each repo:

1. `git -C <checkout> fetch origin <epic branch> <root branch>`, then find where the epic started: `git -C <checkout> merge-base origin/<root branch> origin/<epic branch>`. A repo whose epic hasn't moved from there has nothing to review: leave it out.
2. Create the repo's review worktree, `worktrees/epic-review-<repo>`, on a new fix branch, `<epic name>_review_fixes` (the epic's name without `epic/`, e.g. `csv_export_review_fixes`), the same way a ticket's worktree is made in `references/git.md`. If the worktree or branch is left over from an earlier review, remove them first (`git -C <checkout> worktree remove`, `git -C <checkout> branch -D`); if git refuses, stop and report it.

Then create the next `epic-review-<n>` folder and append `Review · started · <repo> <short epic SHA>, …` to its `progress.md`.

## 2. Review

**Visual pass** — start it first, for each repo it applies to, per [`references/visual-pass.md`](visual-pass.md). It runs on its own in the background while the code review runs here. Wait for both before reporting.

**Code review** — skipped for a `design` only review.

For each repo, invoke the `code-review` skill at **`xhigh`** effort on that repo's whole epic change: the diff from its merge-base to `origin/<epic branch>`, with files read from its review worktree. Say in the request that each ticket was already reviewed alone, so the most valuable findings are the ones only visible across tickets — but don't limit it to those. Run the repos one after another, not at once: each review fans out to many agents.

**Cross-repo check** — when the project spans more than one repo and every stack has now finished (each stack's tickets are all in QA, Done or Canceled, as in step 8 of the orchestrate skill), also check that they fit together. This usually happens in the review of the last stack to finish, so the other repos were reviewed earlier, on their own. Invoke an `Explore` agent with the architecture document's **API contract** and, for each repo, where to read it as built: the review worktree's path for a repo in this review; for any other, its checkout and epic branch, to read with `git -C <checkout> show origin/<epic branch>:<path>` after a `git -C <checkout> fetch origin <epic branch>`. Ask it to compare, for every endpoint the epics add or change:

- the backend as built: route, controller, parameters, and the response it serialises, including error responses;
- the app as built: the request its API service sends, the type and mapper it reads the response with, and how it handles each error;
- the contract.

Each mismatch is a finding (a field named differently, a status code the app doesn't handle, an endpoint the app calls that the backend doesn't have), against the repo that departs from the contract — or both, when the contract itself has a gap. A finding against a repo that isn't in this review is decided like any other; if it's to be fixed, set up that repo's review worktree as in [Set up](#1-set-up) before fixing, and its fix pushes to that repo's epic.

Each review fans out to many reviewers and verifiers and can run for a long time; log `Review · code review · <repo> · running` before each starts, and `Review · cross-repo check · running` before the check.

## 3. Report and decide

Write every finding to `findings.md`, numbered across all repos, then show the developer the same as a table: number, repo, file and line, a one-line summary, and a **recommendation**:

- **Fix** — the review confirmed it (a verifier reproduced it or traced it in the source).
- **Look** — plausible but unconfirmed, or a clean-up whose value is a judgement call.
- **Decide** — a person has to choose before it can be fixed or left.

Add the visual pass's findings from `visual.md`, numbered on from the code review's: **Clear** ones are **Fix**, **Decide** ones stay **Decide**, and **Duplicate** ones are **Fix** when they're the same thing twice and **Look** when that's a judgement call. Where the code review found the same duplicate, keep one. Start the visual part with its coverage line, and show the design and the build's value for each finding, with its image's path.

Below the table, give the detail of each finding: what goes wrong and when, and the fix the review suggests.

**Settle each Decide first.** Ask about each one, or each group that hangs on the same choice, with the recommendation first: **fix** (match the design), **accept** (keep the build), or **ask the designer**. Silence isn't acceptance. An accepted difference goes in the feature document's Decisions with who accepted it, so later checks don't raise it again. One for the designer becomes a deferred finding in a Linear ticket with the design and build images attached (per "Linear" in `references/screenshots.md`). A state that wasn't captured has its own choices: the developer sets up what it needs and it's captured before the review finishes, or they accept it being checked in code only.

Then ask with `AskUserQuestion` about the rest:

- **Fix the recommended ones** (first, as the default) — fix every **Fix** finding; defer every **Look**.
- **Fix all** — fix every finding.
- **Choose** — the developer names which to fix; the rest are deferred.
- **Defer all** — fix nothing.

If anything is deferred, ask how to record it, again with `AskUserQuestion`:

- **Linear tickets** — one ticket per finding in the project, labelled with its repo's `stack:*` label (and its `repo:*` label, when its stack has several repos and this isn't the default), in Todo, **without** `agent:claimable`: the developer releases any they want worked and restarts the orchestrator. Title it after the finding; the description gives what goes wrong, where, the suggested fix, and that it came from the epic review.
- **Feature document** — add the findings to an **Epic review** section at the end of the feature document (fetch it fresh, append, save).
- **Not recorded** — `findings.md` is the only record.

The developer may answer with something else (group some findings into one ticket, record only some); do what they say. Record each finding's decision in `findings.md`.

If nothing is to be fixed, go to [Finish](#6-finish).

## 4. Fix

A headless fixer makes the fixes, one per repo with findings to fix, the same way a worker works a ticket: in that repo's review worktree, kept apart the same way (its own databases, for Rails), under `settings/worker.json`. The orchestrator never writes code. Fixers in different repos can run at the same time, within `max_workers`, counting any ticket workers still running for other stacks; ticks count running fixers as taken slots too.

For each repo with findings to fix — `<review state dir>` below is that repo's fixer folder, `epic-review-<n>-<repo>/`, and `<review folder>` is the review's own `epic-review-<n>/`:

1. Do the repo's stack's setup, per "At claim" in the stack's `environment.md`, using `review` as the ticket ID, unless the visual pass already did.
2. Write `prompt.md`:

   ```markdown
   Fix findings from a code review of the epic branch <epic branch>, following the "Fixing findings" section of <plugin root>/references/epic-review.md.

   - worktree: <review worktree> (your current directory), on branch <fix branch>, cut from <epic branch>.
   - state directory: <review state dir>
   - stack: <stack ID> — use the files in <plugin root>/stacks/<stack ID>/.
   - repo: <owner/repo> — the only repo you work in.
   - findings to fix: numbers <list>, in <review folder>/findings.md. Ignore the others.
   - designs: <where the project's designs are | none>; inventory and images: <visual state dir> (only when there are design findings)

   <the stack's block, per "Worker prompt" in the stack's environment.md, filled in with `review` as the ticket>

   Run until every listed finding is fixed or skipped and summary.md is written, then exit.
   ```

   When there are design findings, add the screenshot width and account lines as in a ticket's prompt.

   Add any skipped quality tools as for a ticket's prompt (see "Worker prompt" in the orchestrate skill). Mutation testing follows the setting saved in `project.md`, or `mutation: on` / `mutation: off` if it was passed with `review`; with neither, it's on. When it's off, add: `Mutation testing: off for this review, by the developer's choice. Don't run it; report the mutation score as "skipped (developer's choice)" in summary.md.`
3. Start it: `<plugin root>/bin/start-worker <review worktree> <review state dir> <plugin root>`, and append `Review · fixing <n> findings · <repo>` to the review's `progress.md`.
4. Wait for it: run `<plugin root>/bin/wait-for-worker <review state dir>` with `run_in_background`. You're notified when the fixer exits. Tell the developer it's running and that `bin/agent-status` shows its progress.

If the fixer's run ends on a usage limit or crashes, resume it once with its session ID (from the run's JSON) and a `resume-prompt.md` saying it stopped before finishing and should carry on from its commits and `summary.md`. After a second failure, stop and report it with the log path.

## 5. Push

For each repo that had a fixer, read its `summary.md` and the fix branch's commits (`git -C <checkout> log --oneline origin/<epic branch>..<fix branch>`), then:

- **Gate clean, every finding fixed or skipped with a reason** — push the commits to the epic:

  ```bash
  git -C <checkout> push origin <fix branch>:<epic branch>
  ```

  Run it alone. It only fast-forwards: if the epic moved since the review started, git rejects it — report that and leave the branch for the developer. Nothing is ever force-pushed.
- **Gate not clean, or a design finding still differs after its recheck** — don't push. Show the developer what failed (from `summary.md`) and ask whether to push anyway or leave the branch for them to finish.

Report each finding's outcome — fixed with its commit, or skipped and why. Record skipped findings the way the developer chose for deferred ones.

## 6. Finish

1. For each repo, unless its fix branch was left for the developer: remove its review worktree (`git -C <checkout> worktree remove`, without `--force`), delete the fix branch (`git -C <checkout> branch -D <fix branch>`), and undo the stack's setup for the review per "Cleaning up" in the stack's `environment.md`.
2. Replace the review's `in progress` line in the Reviews list in `project.md` with its outcome, and each repo's epic SHA after any push.
3. Append `Cleaned up · review <n>` to `progress.md`.
4. End with a short summary: findings fixed and pushed, findings deferred and where they were recorded, and anything left for the developer.

## Fixing findings

**For the fixer** — the headless agent started in step 4. There's no Linear ticket and nobody in the session: never post to Linear, never open a PR, and never push. The orchestrator pushes once you've finished.

Log progress to `<state dir>/progress.md` the way the ticket-workflow skill's "Progress log" section describes, with `Fix <number>` in place of a slice.

1. **Check the branch**: `git branch --show-current` must be the fix branch in the prompt. If it isn't, write that in `summary.md` and exit.
2. **Baseline**: capture the stack's baseline per its `quality-gates.md`, through the prefix in your prompt, and write it to `baseline.md`.
3. **Each finding**, in number order, except that duplicates come first, then shared components, then single screens, so a screen isn't fixed in a component that's about to go:
   1. Read it in `findings.md`, then check it against the real source. If it isn't real, skip it: say what you checked.
   2. If fixing it needs a decision the review didn't settle — a choice between behaviours, a change to the architecture document, a migration on data the client already has — skip it and say what needs deciding.
   3. Otherwise fix it test first, per Phase 5 of the ticket-workflow skill in auto mode: write a test that fails because of the finding, make it pass, and commit with a short, specific message. A clean-up with no behaviour change needs no new test, only the suite still passing.
   4. **A design finding** is fixed to the design's own value, read from its node per `references/design.md`, not from the finding's text. Fix it where it's caused. A change to a style value alone needs no new test; a change to order, defaults, content or behaviour does.
   5. **A duplicate** is fixed by moving every call site to the one that's kept, then deleting the other with its tests, once what they covered is covered elsewhere.
4. **Quality gate**: run Phase 6 of the ticket-workflow skill in auto mode against your baseline and your diff from the epic (`git diff origin/<epic branch>...HEAD`), with up to two retries. Skip the architecture check unless a fix touched a component the architecture document describes.
5. **Recheck the design**, when a fix changed how anything looks, including merged duplicates. Once the gate is clean, capture again every row of `inventory.md` that the changed components appear on, into `<state dir>/media/after/`, and run the `design-checker` on them, per `references/design.md`. Fix what's still clearly wrong and repeat, up to two rounds. Anything left goes in `summary.md` with both values.
6. **Write `summary.md`**: whether the gate is clean (and if not, what still fails), then every listed finding with its outcome — fixed (commit SHA and one line on the fix) or skipped (why) — the gate's figures against the baseline, and the result of the design recheck, with the images' folder.

Follow the stack's style guide, as for any ticket.
