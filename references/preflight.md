# Preflight

The orchestrator runs preflight before it starts any work on a project, and again whenever a saved result looks stale (a check fails mid-run, or the project's environment changed, such as its Docker setup). It runs for one Linear project, from the folder the orchestrator was started in: the client folder holding the project's repos, or a repo's own checkout for a single-repo project (see "Repos" in `references/git.md`).

Every check ends in one of four outcomes:

- ✅ **pass**
- 🔧 **fixed** — preflight made the change itself (only where noted)
- ⚠️ **warning** — work can start, with a limitation stated
- ❌ **blocked** — work can't start; report what's missing and exactly how to fix it

Run every check, then report them all together, so the developer can fix everything in one pass rather than discovering problems one at a time. If anything is ❌, stop there: no claiming, no workers.

## Linear

**BAU projects.** A project with `BAU` as a whole word in its name, in any case, is a BAU project (see "BAU document" in `references/ticket-template.md`). Checks 1, 2 and 8 differ for it, as each says, and it gets one more check after 8.

1. **Project** — the named Linear project exists. Its feature document has an `Epic branch: epic/<name>` line (see `references/ticket-template.md`). ❌ if either is missing: the project needs planning with `feature-planning`.

   It also has a `Stacks:` line (see `references/stack-selection.md`). ❌ if a stack it names has no folder in `stacks/`, or if a stack with several repos has an entry without a bracketed `[repo:<name>]` label, or two entries with the same label: tickets couldn't be told apart. If there's no `Stacks:` line — a project planned before stacks existed:
   - started in a repo's checkout: detect that repo's stack, announce it, and 🔧 add the line under `Epic branch:`, with the checkout's GitHub repo;
   - started in a client folder: ask the developer which of its repos the project uses, detect each one's stack, and 🔧 add the line once they've confirmed it.

   It also has a `Designs:` line: where the designs are, or `none` (see "When it applies" in `references/design.md`). If it has none, ask the developer once, with `AskUserQuestion`, whether the project has designs, and 🔧 add the line under `Stacks:`. Never ❌: if they don't answer, carry on without the line, and workers ask on each UI ticket that has no design. When the designs are in Figma, ⚠️ if the Figma connector isn't available: those tickets' workers will park at the plan gate.

   **BAU project:** the `Designs:` line goes in its BAU document. Instead of a feature document, it has a BAU document with a `Stacks:` line, and no `Epic branch:` line. If it has no BAU document, work out its stacks as for a missing `Stacks:` line above, then 🔧 create the document from the template, with a one-line summary taken from the project's description and an empty **Batches** section. Never ❌ for a missing document.
2. **Architecture** — the project has an architecture document (see `references/architecture.md`), linked from the feature document, with every section filled in and no placeholder ticket identifiers left in "Introduced by". ❌ if it's missing or incomplete: workers running in parallel need the shared design to build against. The fix is `feature-planning`'s "Adding architecture to an existing project".

   **BAU project:** skipped (✅ not needed). Its tickets are unrelated, so there's no shared design.
3. **Statuses** — the project's team has Todo, In Progress, In Review, QA, Done, and Rejected. ❌ if any is missing: name it, and say it's added under team settings → Issue statuses & automations.
4. **Labels** — the team has the `agent` single-select label group with every label in `references/agent-status.md`, and the `stack` single-select group with a `stack:<id>` label for each stack in the `Stacks:` line (see `references/stack-selection.md`). When a stack has several repos, the team also has the `repo` single-select group, with each bracketed `repo:<name>` label in the line. 🔧 Create whatever is missing, with each label's meaning, its stack's name, or its repo (`owner/repo`) as its description.
5. **GitHub automation** — Linear's GitHub integration is connected for **every** repo in the `Stacks:` line, and the team has PR opened → In Review, and PR merged into `epic/*` → QA. The Linear MCP can't read integration or automation settings, so ask the developer to confirm both, naming each repo, and record the confirmation in the project state. ❌ until confirmed.
6. **Claimable tickets with open gaps** — any ticket labelled `agent:claimable` whose description still has a **Gaps** section with unanswered items. ⚠️ for each, naming the ticket: it will be claimed, but its worker will almost certainly park at the plan gate with the same questions. Answer the gaps in the ticket, or remove the label until they are.

   Also ⚠️ for each claimable ticket without a `stack:*` label when the `Stacks:` line names more than one stack: it won't be claimed until it has one. And ⚠️ for each claimable ticket whose `repo:*` label matches none of its stack's entries, when that stack has several repos: it won't be claimed until the label is fixed. A ticket without a `repo:*` label is fine: it goes to the stack's default repo.

## Git and GitHub

Checks 7–10 run for each repo in the `Stacks:` line, and report under the repo's name. Every command names its repo, per "Repos" in `references/git.md`: `git -C <checkout> …`, `gh … --repo <owner/repo>`.

7. **Repo** — the repo's main checkout is found locally, per "Finding the checkouts" in `references/git.md`, and its `origin` is on GitHub. ❌ if it isn't found: name the repo and its expected `origin`, and say to clone it next to the others in the client folder (or start the orchestrator from the client folder, if it was started inside one repo).
8. **Epic branch** — `epic/<name>` exists on the repo's `origin`; every repo uses the same name. 🔧 If it doesn't, create it from the repo's up-to-date root branch, per `references/git.md`.

   **BAU project:** if the BAU document has an open batch, its epic branch exists on `origin`, 🔧 creating it if not. With no open batch there's nothing to check yet: the orchestrator opens a batch, and creates its branch, when it first claims a ticket.

   **Previous batch merged** (BAU projects only) — the most recent finished batch's epic has been merged into the root branch: `git -C <checkout> merge-base --is-ancestor origin/<batch epic> origin/<root branch>`, after fetching both. ⚠️ if it hasn't: the next batch starts from the root branch, so it won't include that batch's work, and the two may conflict when both are merged. Name the branch, and suggest merging it first. Skip the check while a batch is open.
9. **Push access** — `gh auth status` succeeds, and `gh repo view <owner/repo> --json viewerPermission` reports `WRITE`, `MAINTAIN`, or `ADMIN`. ❌ otherwise.
10. **Branch clean-up** — `gh repo view <owner/repo> --json deleteBranchOnMerge`. ⚠️ if off: merged ticket branches will pile up on GitHub; suggest turning on "Automatically delete head branches".

Then, once for the machine, when any stack in `Stacks:` has a **Screenshots** section: `gh pr create --help` lists `--attach`. ⚠️ if not: no PR can carry screenshots until `gh` is upgraded, so every worker's screenshots are exempt (`gh can't attach images`) until then. This check isn't numbered.

And once for the machine, when any stack in `Stacks:` has a **Web guidance** section: run the readiness check in "Setup" in `references/web-guidance.md` (`claude plugin list` shows `modern-web-guidance@googlechrome` enabled). ⚠️ if not, never ❌: workers carry on without web guidance until the plugin is installed. This check isn't numbered either.

## Stack checks

For each entry in the `Stacks:` line — each repo, with its stack — run the "Preflight check" section of the stack's `quality-gates.md`, then the "Preflight checks" section of its `environment.md`, in that repo's checkout. Number them on from 11, in that order, and report them under the stack's name, adding the repo when the stack has several. Two repos of one stack are checked separately: they can differ in tools, Docker setup and everything else these checks record.

- **Quality tools** — a missing tool is ❌, with two ways forward: add it, or **skip that tool for this project**. A test framework can't be skipped. Record skipped tools in the project state; the orchestrator tells every worker, and workers report them as skipped in the baseline and the PR rather than silently leaving them out. Auto mode can't ask for permission to add a dependency mid-ticket, which is why this is settled up front.
- **One worker** — a stack check that says the project runs with one worker caps the project's maximum active workers at 1.
- **Screenshots** — for a stack with a Screenshots section, read `~/.bishop/screenshots.json` (see "Opting out" in `references/screenshots.md`), then run the readiness check for each target that isn't opted out for the stack's repo. A target that isn't ready is ⚠️, never ❌: "set it up, or opt out". List the opted-out targets as ✅ opted out. Read the repo's screen width from the same file (390 when there's none), and ⚠️ when no ready device has it, naming the closest one that will be used and the setup steps for a matching one, per "Screen width" in `references/screenshots.md`. A width is never ❌, and never makes a target not ready. Read the repo's accounts too (see "States and accounts" there), and run the target's readiness check on each account's device: ⚠️ for one that isn't ready. For a stack whose data comes from a server, ⚠️ when there are no accounts listed: workers will ask in their plans for any state the signed-in account doesn't show.

## Headless agent

**Smoke test** — start one short headless run, the way the orchestrator starts a worker, with `settings/worker.json`: ask it to read the Linear project and to run each stack's smoke test command (in the stack's `environment.md`), from that stack's repo checkout. ❌ if it can't reach Linear (connector not connected, or tools not allowed) or a stack's command fails (for example, the Docker socket isn't reachable from the sandbox). Show the error.

## Project state

On success, save the results to `~/.bishop/projects/<project-slug>/project.md`:

- the epic branch, or for a BAU project, that it's a BAU project, the open batch's epic branch (or none), and each finished batch's epic branch
- the project's stacks, from the `Stacks:` line, and for each entry (one per repo, so a stack with several repos has several):
  - its stack, its GitHub repo (`owner/repo`), its `repo:<name>` label and whether it's the stack's default repo (when the stack has several), and the path of its main checkout;
  - what "Project state" in the stack's `environment.md` lists;
  - quality tools skipped for this project;
  - each screenshot target: ready, not ready (and why), or opted out
  - the accounts for screenshots, each with its state, its devices, and whether each device is ready
  - the screen width for screenshots, and whether it's the default or set for the repo
- where the designs are, from the `Designs:` line, or `none`, or that it isn't recorded
- whether `gh` has `--attach`
- the maximum active workers: the orchestrator's setting (default 2), or 1 if a stack check said so
- that the GitHub automation was confirmed, and when

The orchestrator adds a `Mutation testing:` line once preflight passes (see "Mutation testing" in the orchestrate skill). Keep it when preflight rewrites the file.

When the `Stacks:` line gains a repo later (a stack's second repo added to an existing project), run the checks for that repo — 4, 5, 7–10, its stack checks and the smoke test — and add its entry; the rest of the file stands.

Later runs reuse this file and repeat only the cheap checks (1–4, 6, 8, 9, and for a BAU project, previous batch merged) unless a worker fails in a way that points at the saved setup.

A `project.md` written before stacks existed has no stacks: run the full preflight again, and carry over its **Reviews** list (see `references/epic-review.md`) and anything else it records that preflight doesn't rebuild.
