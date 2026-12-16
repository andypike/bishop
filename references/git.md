# Git Conventions

This workflow handles the epic branch, ticket branches, per-slice commits, pushing the ticket branch, and opening the PR. Merging is always the developer's.

## Repos

A Linear project can span several repos — a Rails backend and a React Native app, say, or two Rails apps. The feature document's `Stacks:` line names each stack's GitHub repo, or repos (see `references/stack-selection.md`). A ticket's `stack:*` label decides which repo it's worked in; when its stack has several repos, its `repo:*` label picks one, and a ticket without one goes to the stack's default repo (see "Choosing a ticket's repo" there). Every repo has its own epic branch, with the same name.

- **Interactive mode** and **workers** run inside one repo — the session's checkout, or the worker's worktree — so their git commands are plain, as written below.
- **The orchestrator** (and preflight, the epic review and `feature-planning`) work across repos, so every command names its repo, even when the project has only one: `git -C <checkout> <command>` for git, and `--repo <owner/repo>` for `gh` (`gh pr view <branch> --repo acme/shop-app`). Never `cd` into a repo to run something: commands must start with `git` or `gh` to match their permission rules.

### Finding the checkouts

The orchestrator is started from the **client folder** that holds the project's repos side by side (`~/code/acme/shop-api`, `~/code/acme/shop-app`), or, for a single-repo project, from the repo's own checkout. To find each repo named in `Stacks:`:

1. **Candidates** — the current directory if it's a git repo; otherwise each folder directly inside it that is one.
2. **Match** — `git -C <candidate> remote get-url origin`, normalised to `owner/repo` (both `git@github.com:acme/shop-app.git` and `https://github.com/acme/shop-app` are `acme/shop-app`), against each repo in `Stacks:`.
3. **Record** each repo's checkout path in `project.md`. A repo with no match isn't cloned here; a repo matched twice (two clones) needs the developer to say which one.

## Epic branch

Every feature's work lands on its own **epic branch**, `epic/<feature_snake_name>` (e.g. `epic/csv_export`), created from the up-to-date root branch (`main`, falling back to `master`). `feature-planning` picks the name and records it in the feature document as `Epic branch: epic/<name>`; the feature document is the source of truth for which epic a ticket belongs to. Linear's GitHub automation moves a ticket to QA when its PR merges into `epic/*`, so the `epic/` prefix is load-bearing.

To create a missing epic branch (from the orchestrator or `feature-planning`, with `-C <checkout>` for each repo that needs it):

```bash
git fetch origin <root-branch>
git push origin origin/<root-branch>:refs/heads/epic/<name>
```

A ticket with no feature document has no epic: base its branch on the root branch instead, and say so at the Phase 5 branch gate.

### BAU projects

A BAU project (see "BAU document" in `references/ticket-template.md`) never finishes, so it has no single epic. Its released tickets are worked in **batches**, each on its own epic branch:

```
epic/<project_snake_name>_<YYYY-MM-DD>
```

The date is the day the batch opened, so a month can hold several batches: `epic/shop_bau_2026-12-09`. If a batch already opened that day, add `_2`, `_3` and so on: `epic/shop_bau_2026-12-09_2`. The project name keeps batches apart when a repo has more than one BAU project. The `epic/` prefix is kept, so Linear's automation moves merged tickets to QA as usual.

- **Opening a batch**: the orchestrator opens one when it's about to claim a ticket and the BAU document has no open batch. It creates the branch from the up-to-date root branch in every repo in the `Stacks:` line, as above, appends the batch's section to the BAU document, and records the branch in `project.md`.
- **Closing a batch**: when every ticket claimed into it is in QA, Done or Canceled and cleaned up, and no claimable tickets are left (step 7 of the orchestrate skill). Merging the batch's epic into the root branch is the developer's, like any epic.
- **Which batch a ticket is in**: the one it was claimed into, recorded in its `worker.md` and on the batch's `Tickets:` line. A ticket never moves between batches, except that one rejected after its batch closed is reworked in the next batch, cut from that batch's epic.
- **Interactive mode**: a ticket in a BAU project uses the open batch's epic branch from the BAU document. With no open batch, base the branch on the root branch, and say so at the Phase 5 branch gate.

## Branch naming

`<TICKET-ID>_<brief_snake_case_summary>`, e.g. `ENG-1234_allow_user_searching`.

- `<TICKET-ID>` exactly as it appears in Linear (e.g. `ENG-1234`). Linear links the PR to the ticket from this ID in the branch name.
- Summary: lowercase, words joined with underscores, short (roughly 3-6 words) — enough to identify the ticket at a glance, not the full title.

### Rejected tickets (rework)

A rejected ticket already has a branch, and that work has already been merged into the epic for someone to test — so the rework needs its **own new branch**, never the original one.

`<TICKET-ID>_feedback_<brief_snake_case_summary>`, e.g. `ENG-123_feedback_alter_sort_order`.

- Same ticket ID as the original branch, so the two stay associated.
- `feedback` prefixes the summary, making it obvious at a glance that this branch is reacting to rejection rather than the first implementation.
- Summary describes the rework, not the original ticket — what the rejection asks for.
- If the ticket is rejected again, disambiguate with a different summary, not a counter (e.g. `ENG-123_feedback_fix_empty_state`).

## Before any changes (start of Phase 5)

Nothing gets written — not even a test file — until this is settled:

1. Check the current branch: `git branch --show-current`.
2. If it already matches the expected name for this piece of work, continue — already on the right branch. For a fresh ticket that means it starts with `<TICKET-ID>_`; for a rejected ticket it means it starts with `<TICKET-ID>_feedback_`. Being on the *original* `<TICKET-ID>_` branch does **not** count as already correct for rework — a new feedback branch is still needed.
3. Otherwise, **gate**: ask the developer whether to create the ticket branch now.
4. If approved:
   - Check for uncommitted changes (`git status`). If there are any, stop and ask rather than switching branches or losing them.
   - Find the epic branch from the feature document, or for a BAU project, the open batch in its BAU document (see [BAU projects](#bau-projects)). If it doesn't exist on `origin`, **gate**: ask whether to create it (see [Epic branch](#epic-branch)).
   - Update the epic branch so the new branch starts from current code:
     ```bash
     git fetch origin <epic-branch>
     git checkout <epic-branch>
     git pull --ff-only origin <epic-branch>
     ```
     `--ff-only` fails loudly rather than silently creating a merge commit or diverging — if it fails, stop and ask.
   - Create and switch to the ticket branch: `git checkout -b <TICKET-ID>_<summary>` (or `<TICKET-ID>_feedback_<summary>` for a rejected ticket).

**Auto mode:** the orchestrator settles the branch before the worker starts, by creating a worktree on it, in the repo of the ticket's stack:

```bash
git -C <checkout> fetch origin <epic-branch>
git -C <checkout> worktree add --no-track -b <ticket-branch> <worktree-path> origin/<epic-branch>
```

`--no-track` matters: without it the ticket branch tracks the epic, so a bare `git push` would target the epic.

If the ticket branch already exists locally (a ticket re-claimed after an error), attach it instead: `git -C <checkout> worktree add <worktree-path> <ticket-branch>`. The worker only verifies the branch, per Phase 5.

## End of each TDD slice

After the implementation review gate in Phase 5 (step 5), before moving to the next slice:

1. **Gate**: ask the developer whether to commit this slice's changes.
2. If approved:
   - Re-check the current branch is still the one settled at the start of Phase 5 for this ticket. If not, stop and ask — don't commit blind.
   - Stage only the files touched by this slice, not a broad `git add -A`.
   - Commit with a short, specific message: `<TICKET-ID>: <what this slice does>`.
3. Move to the next slice.

**Auto mode:** commit every slice without the gate, with the same branch re-check and staging. If the branch re-check fails, park with `agent:needs-input`. Parking mid-implementation adds a WIP commit, per `references/escalation.md`.

## Pushing

Push only the ticket branch, and only forward:

```bash
git push -u origin <ticket-branch>
```

Run it exactly like that: **alone**, as the whole command. `git push`, `git fetch`, `git merge` and `gh` reach GitHub only because the sandbox exempts commands that *start* with them. Anything else in the command breaks that match, so it runs sandboxed and GitHub refuses it:

- Nothing before it: no `cd <dir> &&`, no `VAR=value`, no `;`. `cd media && gh pr create …` fails with `Post "https://api.github.com/graphql": user denied`.
- Nothing after it: no pipe, redirect or `&&`. `git push … | tail` fails with "Broken pipe".

If a command needs files from another folder, give their absolute paths instead of changing into that folder. The same applies to every `gh` command below.

**Workers push from inside the worktree.** A bare `git push` works on the repo of the shell's current directory, so it must be the worktree. Workers can't name the repo another way: `git -C`, `--git-dir` and `--work-tree` are denied to them, and so is running the push with the sandbox off. So:

- **Never change directory** out of the worktree, not even into the state directory to write `progress.md` or `pr-body.md`: give those files' absolute paths instead. The state directory is inside another git repo, so a push from there pushes the wrong repo or fails.
- **Before pushing**, if any earlier command changed directory, return first with `cd <worktree>` as a command of its own, then push.

**A push or `gh` call refused by a permission rule or the sandbox isn't a rejection.** "Permission … has been denied", `sandbox proxy … user denied` and `deny network-outbound github.com` all mean the command's form was wrong, not that GitHub refused it. Run `pwd`; if it isn't the worktree, run `cd <worktree>` alone; then retry the command once in the exact form above. Park only if that retry is refused too, and quote both errors in the parking comment.

The epic, root, and every other branch are read-only to this workflow. If GitHub rejects a push (non-fast-forward, protected branch, no access), stop — interactive mode asks the developer; auto mode parks with `agent:needs-input`.

Interactive mode pushes at the Phase 8 gate. Auto mode pushes when it parks after implementation has started, and at the end of Phase 8.

## Bringing in the epic

**Auto mode only.** A worker brings the latest epic into its ticket branch:

- at the start of Phase 5, since tickets it builds on may have merged while the plan waited for approval;
- whenever the developer asks for it, for example in a plan approval;
- when its open PR conflicts with the epic (see "Resolving merge conflicts" in the ticket-workflow skill).

It always merges, using these two commands:

```bash
git fetch origin <epic-branch>
git merge --no-edit origin/<epic-branch>
```

Run each alone, as with `git push`. If the branch has no commits of its own yet, the merge is a fast-forward. Otherwise it adds a merge commit, so nothing is ever force-pushed and the history a reviewer may have seen stays put. A request to rebase onto the epic, or to fast-forward the branch, is met by this merge. Log that as an assumption rather than parking. Rebasing, `--ff-only` and any other merge are denied to workers. They may run only these two commands and `git merge --abort`, and must never merge `main`, `master`, or another ticket's branch.

If the merge stops on conflicts, `git status` lists the conflicted files. Resolve each one in the file itself, `git add` it, then `git commit --no-edit` to complete the merge. To give up and leave the branch as it was, `git merge --abort`. When the branch has been pushed, push it again as usual; an open PR updates itself.

## Opening the PR

Write the body to a file (auto mode: `<state dir>/pr-body.md`; interactive: under `$TMPDIR`), then:

```bash
gh pr create --base <epic-branch> --head <ticket-branch> --title "<TICKET-ID>: <ticket title>" --body-file <body file>
```

Run it alone, as with `git push` above: the command starts with `gh`, never with `cd`.

**With screenshots**, add `--attach <absolute path>` for each image the body links, before and after alike, per "Uploading" in `references/screenshots.md`. gh uploads them and swaps the local paths for GitHub URLs. If an upload fails, gh still creates the PR, exits with an error and prints its URL. **Never run `gh pr create` again**: finish with `gh pr edit <number> --body-file <body file> --attach <file> …`. If that fails too, replace the table with `Screenshots skipped: upload failed` and update the body without attachments.

PR body template:

```markdown
Closes <TICKET-ID> — <Linear ticket URL>

## Summary
<what was implemented, briefly>

## Screenshots
<the before and after table and any skip lines, per references/screenshots.md; omit the section when the ticket had no Screenshots section>

## Design check
<the result, accepted differences and fixes, or the skip line, per "Showing the result" in references/design.md>

## Quality metrics (baseline → after)
<the lines in the stack's Metrics section (stacks/<stack>/quality-gates.md); a skipped tool says "skipped">

## Code review findings
- **Fixed**: <one line each>
- **Added**: <scope added during review>
- **Rejected**: <finding, and what was verified>
- **Already approved**: <finding that matched an earlier decision>

## Correctness check
<verdict; "No gaps found" when clean>

## Assumptions
<every assumption logged on the ticket; "None" if none>

## Deployment tasks
<one command per line, per "Deployment tasks" in references/ticket-template.md; "None" if none>
```
