---
name: orchestrate
description: Run auto mode for one Linear project — claim released tickets, start a headless agent per ticket in its own git worktree, resume agents when a developer responds in Linear, and clean up after merge. One invocation is one tick; run it on a loop. Use when the user wants to start or run the orchestrator, run auto mode, or have agents work a project's tickets.
---

# Orchestrate

The orchestrator runs auto mode for **one Linear project**. Each invocation of this skill is one **tick**: look at the project in Linear and at the workers on this machine, act on what changed, report, and stop. Run it on a loop so ticks repeat.

**BAU projects.** A project with `BAU` as a whole word in its name is long-lived and never finishes. Its tickets are worked in **batches**, each on its own dated epic branch, and the loop stops when a batch is done rather than when the project is (see "BAU projects" in `references/git.md`, and "BAU document" in `references/ticket-template.md`). Where this skill says "the epic branch" or "the feature document", a BAU project uses the ticket's batch epic and the BAU document. The steps below say what else differs.

The orchestrator never writes code. Workers do: each is a headless `claude -p` running `ticket-workflow` in auto mode, in its own git worktree, kept apart from the others as its stack's `environment.md` describes (for Rails: its own databases). The orchestrator decides which tickets get a worker, starts and resumes workers, notices when they finish or fail, and cleans up after merge.

References:

- [`references/agent-status.md`](../../references/agent-status.md) — statuses, labels, the claim rules, and the label **swap**. Every label change here follows it.
- [`references/preflight.md`](../../references/preflight.md) — the checks run before any work starts, and the project state they produce.
- [`references/stack-selection.md`](../../references/stack-selection.md) — how each ticket's stack, and repo, are chosen at claim.
- `stacks/<stack>/environment.md` — for each stack the project uses: how workers are kept apart, the setup at claim and clean-up, and the stack's part of the worker prompt.
- [`references/git.md`](../../references/git.md) — the project's repos and how every command names its repo, the epic branch, ticket branch names, and creating worktrees.

**Every git and `gh` command here names its repo**: `git -C <checkout> …` and `gh … --repo <owner/repo>`, using the ticket's repo — the one chosen for it at claim and recorded in its `worker.md`, with its checkout in `project.md` (see "Repos" in `references/git.md`). That holds even for a single-repo project.
- [`references/epic-review.md`](../../references/epic-review.md) — the optional review of a repo's whole epic once its stack's tickets have all merged, and fixing what it finds.

## Starting the orchestrator

From the **client folder** that holds the project's repos side by side, start a session with the orchestrator's settings, then loop the skill. For a project with a single repo, its own checkout works too.

```bash
cd ~/code/<client>
claude --settings <plugin root>/settings/orchestrator.json
```

```
/loop 5m /bishop:orchestrate "<Linear project name>"
```

An optional `max_workers: <n>` after the project name sets how many workers may run at once (default 2), across all the project's repos: they share one Claude account's usage limits. The orchestrator never runs more than preflight allows for the project.

An optional `mutation: on` or `mutation: off` after the project name settles whether this run's tickets get mutation testing. Without it, the first tick asks (see [Mutation testing](#mutation-testing)).

Keep the session open while auto mode should run. Stopping the loop stops new work; workers already running finish their current run. The orchestrator stops its own loop once the project is finished (step 7).

`/bishop:orchestrate "<Linear project name>" review [<stack ID>] [design]` — with `review` after the project name — doesn't tick: it runs an epic review straight away, per `references/epic-review.md`, of the named stack's repo, or of every repo whose epic changed since its last review when no stack is named. With `design` at the end, it only compares the screens with their designs and looks for duplicate components (see `references/visual-pass.md`). Run it without a loop, after stopping any loop for the project.

## State

Everything the orchestrator knows between ticks is in Linear or on disk, never in the conversation — each tick starts by reading it.

```
~/.bishop/projects/<project-slug>/
  project.md                        preflight results (see references/preflight.md)
  status.json                       tickets, labels and links for the menu bar app, rewritten every tick
  worktrees/<TICKET-ID>/            one git worktree per ticket, in the repo of the ticket's stack
  <TICKET-ID>/
    worker.md                       stack, repo, branch, epic branch, worktree, mutation testing on/off, session ID, crash count, run count
    prompt.md                       the worker's first prompt
    run-<n>.json, run-<n>.stderr    output of each worker run
    pid                             PID of the running worker, while one runs
    baseline.md, pr-body.md, …      written by the worker itself
    deployment-tasks.md             the ticket's deploy-time commands, written by the worker
    progress.md                     one line per step, appended by the worker and the orchestrator
  epic-review-<n>/                  one folder per epic review (see references/epic-review.md)
```

`progress.md` is what `bin/agent-status` shows. The worker's lines are defined in the ticket-workflow skill's "Progress log" section; the orchestrator appends its own, in the same format, at claim, resume and clean-up:

```bash
echo "$(date +%H:%M) · Claimed · <ticket branch>" >> <ticket state dir>/progress.md
```

`<project-slug>` is the Linear project's name in lowercase snake_case. State belongs to the project, not a repo: a project can span repos, and the orchestrator can be started from any of them.

## Each tick

Do these in order. Each step reads the state the previous step left, so a crash mid-tick is repaired by the next tick.

1. **Preflight** — if `project.md` doesn't exist, run `references/preflight.md` in full and stop this tick if anything is ❌. Otherwise repeat only its cheap checks. Once it passes, on the first tick after the loop starts, settle [mutation testing](#mutation-testing) before going on to step 2.
2. **Reap** — find workers that have stopped since the last tick, and work out why.
3. **Clean up** — for tickets that reached QA or Done.
4. **Resume** — tickets a developer has responded to.
5. **Claim** — new claimable tickets, while worker slots are free.
6. **Report** — one short summary.
7. **Finish** — stop the loop if the project has nothing left to do.
8. **Offer epic reviews** — for each stack whose tickets have all finished since its epic was last reviewed.

Steps 4 and 5 share the worker slots: resumes go first, so work already underway finishes before new work starts. A slot is a **running** worker — a ticket parked on a 🔴 label holds no slot.

## Mutation testing

Mutation testing is usually the slowest quality check, so the developer chooses, each time they start the loop, whether the tickets claimed in that run get it. It's **on** unless they say otherwise. One answer covers every stack in the project.

**Is this a new start?** Every tick runs with the same arguments, so compare this run's ID with the one saved in `project.md`. The run ID is the session ID (`printenv CLAUDE_CODE_SESSION_ID`, run alone) plus the loop's job ID: in `CronList`, the job whose prompt is this skill for this project, or `none` if there isn't one. A different ID, or none saved, means the loop has just been started, whether in a new session or again in the same one. So does a `mutation:` argument that differs from the saved setting. A self-paced loop has no job, so starting one again in the same session keeps the saved setting unless `mutation:` is passed.

**On a new start**, settle the setting, then save it in `project.md` with the run ID, replacing the previous line:

```markdown
Mutation testing: <on | off> · run <session ID>/<job ID or none>
```

- **`mutation: on` or `mutation: off` was passed**: use it, without asking.
- **Every repo's mutation tool is already skipped for the project** (recorded at preflight): don't ask. Save `on`; the project's skips still apply.
- **Otherwise**, ask with `AskUserQuestion`: "Run mutation testing on the tickets claimed in this run?"
  - **Yes** (first, as the default): each ticket's quality gate includes mutation testing.
  - **No, skip it**: faster tickets. The other checks still run, and each PR says mutation testing was skipped.

  If the developer dismisses the question or gives no clear answer, it's **on**.

**On any later tick**, use the saved setting and don't ask.

**It applies to tickets as they're claimed.** Step 5 records the setting in the ticket's `worker.md` and writes it into its prompt, and the ticket keeps it until it's cleaned up: never change it on a resume, whatever this run's setting is. A Rejected ticket claimed again is a new claim, so it takes the current setting. Epic reviews use the setting saved in `project.md` (see `references/epic-review.md`).

## Starting a worker

Always through the launcher, so the command stays simple and every run is recorded the same way:

```bash
<plugin root>/bin/start-worker <worktree> <ticket state dir> <plugin root> [<session ID>]
```

- Without a session ID it starts a new worker from `<ticket state dir>/prompt.md`.
- With one, it resumes that session from `<ticket state dir>/resume-prompt.md`.

It starts the worker in the background with `settings/worker.json`, writes its PID to `pid`, sends its output to the next `run-<n>.json` / `run-<n>.stderr`, and returns at once. The worker's session ID is read from that run's JSON once it ends (step 2).

## Step 2 — Reap

For every ticket folder with a `pid` file, check the process with `kill -0 <pid>`. Still alive: it's running and holds a slot; leave it, unless it's hung (below). Gone: the run has ended — delete `pid`, read the newest `run-<n>.json` (record its `session_id` in `worker.md` if it's the session's first run), read the ticket's current label, and decide which of these happened:

- **Usage limit** — the run ended in error and its `result` or stderr mentions a usage or rate limit. Not the worker's fault: don't count it as a crash. Pause the project (see [Usage limits](#usage-limits)) and mark the ticket in `worker.md` to resume once the pause ends.
- **Parked** — the label is `agent:awaiting-approval`, `agent:needs-input`, or `agent:gate-failed`. The worker stopped on purpose; nothing to do until the developer responds.
- **Finished** — the label is `agent:pr-open`. Mark the ticket finished in `worker.md`. If `worker.md` marks it as resolving conflicts or addressing review feedback, clear that mark instead.
- **Crashed** — anything else: the label is still `agent:planning` or `agent:working`, or the run JSON is empty or ends in an error. Add one to the crash count in `worker.md`. After the first crash, mark the ticket to resume. After the second, post the error comment and swap the label to `agent:error`; the developer takes it from there.

### Hung workers

Now and then a worker finishes its work (its label set, its last message written) but its `claude -p` process doesn't exit. Its run JSON is only written when the process exits, so the run never ends and the worker keeps its slot. A live worker is **hung** when all of these hold:

- **Its label is one a worker sets when it stops:** `agent:awaiting-approval`, `agent:needs-input`, `agent:gate-failed` or `agent:pr-open`.
- **Its session has been quiet for 10 minutes:** the session transcript hasn't changed for that long, and its last entry is the worker's closing message, not a tool call waiting for its result.
  - The transcript is `~/.claude/projects/<dir>/<session ID>.jsonl`. `<dir>` is the worktree's absolute path with every character that isn't a letter, a digit or `-` replaced by `-`.
  - On a session's first run, `worker.md` has no session ID yet: use the newest `.jsonl` in that folder.
- **It has no child processes:** `pgrep -P <pid>` prints nothing.

Stop a hung worker with `kill <pid>`, check it has gone, then reap it as above. Two things are different:

- Its run JSON is empty, but that doesn't make it a crash: decide from the label.
- On a first run, take the session ID from the transcript's file name.

Say in the report that it was stopped, and why.

If any condition doesn't hold, leave the worker running, however quiet it seems. A worker running a long command (mutation testing can take 40 minutes) still has the child process and its `agent:planning` or `agent:working` label. If a worker looks stuck but isn't hung by this test, report what you see and let the developer decide.

## Step 3 — Clean up

For each ticket that has a `worker.md` not yet marked cleaned up, and whose Linear status is now QA, Done, or Canceled:

1. If a worker is still running (only possible for Canceled), stop it: `kill <pid>`.
2. **Record deployment tasks** — skip for Canceled, or if `worker.md` already marks them recorded (a re-claim after Rejected writes a fresh `worker.md`, so rework gets recorded too). Read `<ticket state dir>/deployment-tasks.md`, then merge its commands into the **Deployment tasks** section of the feature document (under the ticket's repo, when the project has several; for a BAU project, the Deployment tasks of the batch in the ticket's `worker.md`), per "Deployment tasks" in `references/ticket-template.md`: fetch the document fresh, add only lines that aren't already there, and save it. Then mark them recorded in `worker.md`. If the file is missing, read the list from the PR body's Deployment tasks section instead (`gh pr view <branch> --repo <owner/repo> --json body`), and say so in the report.
3. Remove the worktree: `git -C <checkout> worktree remove <worktree>`. Without `--force`: if git refuses because of uncommitted changes, leave the worktree, report it, and carry on with the rest.
4. Delete the local ticket branch: `git -C <checkout> branch -D <ticket branch>`.
5. Undo the stack's per-worker setup, per "Cleaning up" in the stack's `environment.md` (for Rails: drop the worker's databases).
6. Remove the ticket's `agent:*` label (`removeLabels` only — there's nothing to swap to).
7. Mark `worker.md` cleaned up and append `Cleaned up · <status>` to `progress.md`. Keep the ticket folder: its run logs are the record of what happened.

A ticket cleaned up after QA can come back as Rejected and be claimed again; that claim starts a new worktree, branch, and session, and the run numbering carries on.

## Step 4 — Resume

Skip this step while the project is paused. A ticket needs resuming when its label is `agent:plan-approved` or `agent:answered` (the developer has responded to a plan or question, or asked for changes on an open PR), when step 2 marked it after a crash or a usage limit, or when its open PR has merge conflicts.

**Finding conflicted PRs** — for each ticket labelled `agent:pr-open` and still In Review, check whether its PR can merge, running this alone:

```bash
gh pr view <ticket branch> --repo <owner/repo> --json mergeable -q .mergeable
```

`CONFLICTING` means another ticket merged first and the PR can no longer merge into the epic: it needs resuming. `MERGEABLE` needs nothing. `UNKNOWN` means GitHub hasn't worked it out yet; check again next tick. Swap the label to `agent:working` only when you start its worker (below), and mark `worker.md` as resolving conflicts.

**Review feedback** — a ticket labelled `agent:answered` whose `worker.md` marks it finished (its PR is already open) is review feedback, not a reply to a parked question. Before resuming it, gather the feedback, because workers can't call `gh api`. Run each command alone:

```bash
gh pr view <ticket branch> --repo <owner/repo> --json number,url,reviews,comments
gh api repos/<owner/repo>/pulls/<number>/comments
gh pr checks <ticket branch> --repo <owner/repo>
```

Write them to `<ticket state dir>/review-feedback.md`, under three headings:

- **Reviews** — each review's state and body.
- **Comments** — the PR's conversation comments and inline comments not written by the agent, each with author, file and line, and its `id` (for a threaded reply).
- **Failing checks** — each failed check's name and link, or "All checks passing".

Skip comments the worker has already answered, using the date of its last "Review feedback addressed" comment on the PR. Mark `worker.md` as addressing review feedback.

For each ticket needing a resume, while a slot is free:

1. Write `resume-prompt.md` for the reason:
   - **Developer responded**: `<TICKET-ID>'s label is now <label>. Resume in auto mode per the ticket-workflow skill's "Resuming in auto mode" section: read every comment posted since your last parking comment, apply them, and continue.`
   - **Review feedback**: `<TICKET-ID>'s label is now agent:answered: the developer has asked for changes on its open PR. Follow the ticket-workflow skill's "Addressing review feedback" section. The PR's review comments and checks are in <ticket state dir>/review-feedback.md.`
   - **After a crash or usage limit**: `Your previous run stopped before finishing (<reason>). Resume in auto mode where you left off: check the branch's commits and your comments on the ticket for what's already done, then continue.`
   - **Merge conflicts**: `<TICKET-ID>'s PR no longer merges into <epic branch>: other work merged first and conflicts with it. Follow the ticket-workflow skill's "Resolving merge conflicts" section.` Swap the label from `agent:pr-open` to `agent:working` before starting the worker.
2. Append `Resumed · <label, review feedback, crash / usage limit, or merge conflicts>` to `progress.md`.
3. Start the worker with its session ID.

If the session can't be resumed (the run ends at once with an error saying the conversation wasn't found), start a fresh worker from `prompt.md` instead, with this line added at the top: `You are resuming work on this ticket in a fresh session: rebuild your context first, per the skill's "Resuming in auto mode" section.`

## Step 5 — Claim

Skip this step while the project is paused or no slot is free.

1. List the project's issues once, with status, labels, priority, and relations. Find the claimable tickets per the rules in `references/agent-status.md`. A blocker in another project isn't in the listing: fetch it individually. While any backend ticket is unfinished, app tickets aren't claimable (rule 5 there), even if a slot would sit idle; say so in the report when that's what's holding them.
2. Take them in order: priority (Urgent first, no priority last); at equal priority, Rejected before Todo; then oldest first.
3. **BAU project: open a batch** if there are claimable tickets, a slot is free, and the BAU document has no open batch. Name its epic branch per "BAU projects" in `references/git.md`, checking `origin` for one already opened today, and create it from the up-to-date root branch in every repo in the `Stacks:` line. Then append the batch's section to the BAU document, record the branch in `project.md` as the open batch, and say in the report that the batch opened. A tick that has nothing to claim opens no batch, so there are no empty batches.
4. For each, while a slot is free:
   1. **Choose its stack and repo**, per "In auto mode" in `references/stack-selection.md`. A ticket that needs a `stack:*` label and has none isn't claimable: skip it and say so in the report. Nor is one whose `repo:*` label matches none of its stack's repos; a ticket with no `repo:*` label goes to its stack's default repo.
   2. **Claim it** — one `save_issue` call that sets the status to In Progress and swaps `agent:claimable` for `agent:planning`. If the swap fails, someone changed the ticket in the meantime: skip it this tick.
   3. **Name the branch** per `references/git.md`, summarising the ticket's title. For a Rejected ticket, use the `_feedback_` form, summarising what the developer's rejection comments ask for.
   4. **Create the worktree** from the epic branch (for a BAU project, the open batch's epic; add the ticket to that batch's `Tickets:` line in the BAU document), in the ticket's repo, per the auto mode section of `references/git.md`, then do the stack's setup, per "At claim" in the stack's `environment.md` (for Rails: copy in the gitignored files and create per-worker databases).
   5. **Write `worker.md` and `prompt.md`**, from the template below, recording the epic branch and this run's mutation testing setting in `worker.md`, and append `Claimed · <ticket branch>` to `progress.md`.
   6. **Start the worker.**

### Worker prompt

```markdown
Use the bishop:ticket-workflow skill in auto mode to work Linear ticket <TICKET-ID>.

- mode: auto
- ticket: <TICKET-ID>, in the Linear project "<project>". The orchestrator has claimed it: status In Progress, label agent:planning.
- stack: <stack ID> — use the files in <plugin root>/stacks/<stack ID>/.
- repo: <owner/repo> — the only repo you work in.
- worktree: <worktree> (your current directory), on branch <ticket branch>, cut from <epic branch>.
- epic branch: <epic branch>
- designs: <where the project's designs are | none | not recorded: ask when a UI ticket has none>
- state directory: <ticket state dir>

<the stack's block, per "Worker prompt" in the stack's environment.md>

Run until you park the ticket or open the PR, then exit.
```

Fill in the stack's block from the ticket's repo's entry in `project.md` (a stack with several repos has one entry for each, and they can differ). If `project.md` lists skipped quality tools, add: `Skipped for this project by the developer: <tools>. Don't run them; report them as skipped in the baseline and the PR.` If mutation testing is off for this run (see [Mutation testing](#mutation-testing)), add: `Mutation testing: off for this ticket, by the developer's choice. Don't run it at any point, including after a resume; report the mutation score as "skipped (developer's choice)" in the final comment and the PR.` For a Rejected ticket, add to the ticket line: `This is rework after QA: the developer's comments since the last merge are the scope.`

Screenshots come in the stack's block, which lists each target that isn't opted out as ready or `not ready: <reason>`. Screenshots are mandatory for UI changes: a target that isn't ready doesn't stop the claim (planning needs no device), but the worker flags it in its plan and parks if it's still not ready when it captures. After the stack's block, add `Screenshot width: <width> (<the default | set for this repo>), per "Screen width" in references/screenshots.md.`, read from `~/.bishop/screenshots.json` at claim. When the repo lists accounts there, add one line for each: `Screenshot account <name>: <state>; <target> on <device><, not ready: <reason>>`. If `project.md` says `gh` has no `--attach`, replace them all with `Screenshots: skipped: gh can't attach images (upgrade gh)`.

## Step 6 — Report

End the tick with one short summary: each ticket the orchestrator is tracking with its current state, then `running <n>/<max>`, how many tickets wait on a developer (🔴), whether mutation testing is on or off for new tickets, and the pause end time if paused. Mention anything the tick couldn't do (a worktree git refused to remove, a ❌ preflight check).

Then write the status file, below. Write it every tick, even one stopped by a ❌ preflight check: its age is how the menu bar app tells that the orchestrator has stopped ticking.

### Status file

`<project state dir>/status.json` is the Linear side of the menu bar app's view (`apps/menubar`). The app reads only local files, so this file is how it learns labels, statuses and links. Rewrite it whole each tick:

```json
{
  "project": "<Linear project name>",
  "project_url": "<Linear project URL>",
  "loop": "running",
  "paused_until": null,
  "max_workers": 2,
  "tickets": [
    {
      "id": "ENG-1234",
      "title": "<ticket title>",
      "url": "<Linear issue URL>",
      "status": "In Progress",
      "label": "agent:working",
      "pr_url": null,
      "worktree": "<worktree path, or null>"
    }
  ]
}
```

- **`loop`** — `running`; `paused` during a usage-limit pause, with `paused_until` as an ISO 8601 time; `finished` on the tick that stops the loop (step 7).
- **`tickets`** — every ticket in the project that carries an `agent:*` label or has a `worker.md` not yet marked cleaned up. Read statuses and labels from this tick's project-wide issue listing; if step 5 was skipped, list the issues once now.
- **`label`** — the ticket's `agent:*` label, or `null` once cleaned up.
- **`pr_url`** — for a ticket labelled `agent:pr-open`: the PR URL from the issue's GitHub attachment, or `gh pr view <ticket branch> --repo <owner/repo> --json url -q .url`. Record it in `worker.md` once found, rather than looking it up every tick.

Write it with the Write tool, valid JSON, nothing else in the file.

## Step 7 — Finish

For a BAU project, see [Finishing a batch](#finishing-a-batch) instead.

The project is **finished** when all of these hold after this tick:

- every issue in the project is in QA, Done, or Canceled — none left for the developer to release;
- no worker is running (no `pid` files);
- every `worker.md` is marked cleaned up.

Then end auto mode for the project: set `loop` to `finished` in `status.json`, cancel the loop that runs this skill, and end the report with `Project finished — loop stopped.` For a fixed-interval loop, find its job with `CronList` (the one whose prompt is this skill for this project) and delete it with `CronDelete`; for a self-paced loop, stop it rather than scheduling another wakeup. Don't ask first — finishing is the expected end of the run.

Then go on to step 8: any stack that finished on this tick still gets its epic review offer.

If a clean-up step failed (a worktree git refused to remove), the project isn't finished: the loop keeps running so the next tick retries, and the report keeps saying what's stuck.

A ticket in QA that comes back as Rejected after this needs the orchestrator started again.

### Finishing a batch

A BAU project never finishes, so step 7 looks at its open batch instead. The batch is **finished** when all of these hold after this tick:

- every ticket on the batch's `Tickets:` line is in QA, Done, or Canceled;
- no ticket in the project is claimable (per `references/agent-status.md`): nothing released is still waiting;
- no worker is running (no `pid` files);
- every `worker.md` is marked cleaned up.

Then close it: change the batch's heading in the BAU document from `— open` to `— finished <YYYY-MM-DD>`, record it in `project.md` as finished, with no open batch, and stop the loop as above, ending the report with `Batch <epic branch> finished — loop stopped.` Merging its epic into the root branch is the developer's. The next start of the orchestrator opens a new batch when it claims a ticket.

With no open batch there's nothing to finish: the loop keeps running, and the report says it's waiting for tickets to be released.

## Step 8 — Offer epic reviews

Each stack's tickets merge into the epic branch in that stack's repo, so a repo's epic is complete once its stack's tickets are, even while other stacks still have work. That's the time to review it as a whole. When a stack has several repos, each repo counts as a stack of its own here, with the tickets worked in it (from their `worker.md`), and is offered on its own. A stack is **finished** when it has at least one ticket in the project (by its `stack:*` label; for a BAU project, in the batch that is open, or that finished on this tick) and, after this tick:

- every one of its tickets is in QA, Done, or Canceled;
- none of them has a worker running;
- every one of their `worker.md` files is marked cleaned up.

For each finished stack whose repo's epic has changed since its last review (see "Reviews" in `references/epic-review.md`; `git -C <checkout> fetch origin <epic branch>` first, running it alone), offer an **epic review** of that repo, per "Offering it" there: a code review of the whole epic, plus a visual pass over its screens when it changes UI, with the developer choosing which findings to fix as new commits on it. Offer one stack at a time; a stack already reviewed or declined at its current epic isn't asked again, so later ticks skip it.

The review runs in this session, so no ticks run while the question is open or the code review runs: the other stacks' workers carry on, but nothing reaps, resumes or claims until it ends. While its visual pass or fixers run on their own, the session waits in the background and ticks run again; they leave the review's worktrees and `epic-review-*` folders alone (a fixer's `pid` isn't a ticket's), count running fixers against `max_workers`, and skip offering a repo whose review is in progress. Nothing else changes the reviewed repo's epic meanwhile, since its stack has no tickets left. When the project has finished (step 7), the loop is already stopped; otherwise it carries on afterwards.

## Usage limits

Every worker runs under the developer's Claude account, so running out of usage stops all of them, not just one. When a run ends on a usage or rate limit:

- record a pause in `project.md` until the reset time given in the error, or 30 minutes from now if none is given;
- while paused, ticks still reap, clean up, and report, but don't resume or claim;
- after the pause, resume the affected tickets first (step 4), then claim as normal.

## Comments

The error comment follows the agent comment style in `references/escalation.md`.

**Error** — posted with the swap to `agent:error`:

```markdown
**🤖 Agent — Error**

The agent stopped unexpectedly twice on this ticket and won't retry again.

**Last run** — <what the run ended with: the error, or the last lines of stderr>

**Branch** — `<ticket branch>`, in the worktree at `<worktree>`. Logs: `<ticket state dir>`.

Fix what's needed (on the branch, or by commenting), then swap to `agent:answered` to resume.
```
