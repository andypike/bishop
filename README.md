# Bishop - Not bad for a human.

A Claude Code plugin that takes a feature from idea to reviewed pull requests, working from Linear.

- **Plan** a feature into small, vertical-slice Linear tickets with an agreed architecture.
- **Build** each ticket test-first in small reviewed batches, then check it against a quality gate and the ticket before opening a PR.
- Work tickets **with you** step by step, or in **auto mode**, where agents work a project's tickets in parallel and stop only when they need you.

It supports Ruby on Rails and React Native (Expo) today.

## Skills

| Skill | What it does |
| --- | --- |
| `feature-planning` | Turns a feature brief into Linear tickets, a feature document and an architecture document. |
| `ticket-workflow` | Works one Linear ticket: plan, TDD in small batches, quality gate, correctness check, PR. |
| `orchestrate` | Auto mode: runs agents on a Linear project's released tickets in parallel, one worktree each. |
| `statement-of-work` | Writes a client Statement of Work for a planned Linear project, ready to export to PDF. |
| `react-native-upgrade` | Upgrades an Expo / React Native app one SDK at a time, with a record of each upgrade. |

## Prerequisites

- A Linear MCP connector configured in the Claude Code session (used to read and create tickets, create feature documents, and post comments).
- Optional: a Figma MCP connector, when tickets link to Figma designs. Auto mode workers may read designs, tokens, screenshots and assets through it, but never change a Figma file (`settings/worker.json` allows only its read tools, and downloads from `www.figma.com`).
- For each stack the project uses, what `stacks/<stack>/` asks for. For Rails:
  - Target project uses RSpec or Minitest, and ideally already has RuboCop and RubyCritic configured (the workflow will ask before adding either).
  - [Evilution](https://github.com/marinazzio/evilution) for mutation testing — used instead of `mutant`, which requires a paid license for private code. Add `gem "evilution", group: :test` to the target project's Gemfile.
  - The project runs in Docker via `docker-compose`/`docker compose`. All Ruby/Rails commands (tests, RuboCop, RubyCritic, Evilution) run inside the container, never on the host — see `stacks/rails/environment.md`.
- For React Native (Expo, TypeScript):
  - Jest with the `jest-expo` preset and React Native Testing Library, TypeScript, ESLint and Prettier.
  - [Stryker](https://stryker-mutator.io/) for mutation testing — experimental. It's installed once per machine in `~/.bishop/tools/stryker`, not in the project (auto mode's preflight installs it); see `stacks/react-native/quality-gates.md`.
  - Commands run on the host, under the Node version in `.nvmrc` — see `stacks/react-native/environment.md`. Builds and over-the-air updates stay with the developer.

The prerequisites above are for the ticket workflows. `react-native-upgrade` runs on the host and needs no Linear or Docker. It needs the Node version from the project's `.nvmrc`, and ideally Xcode and the Android SDK. Whatever can't be built locally is verified with EAS builds.

Auto mode needs a little more setup on your machine, Linear team and repo: see [Auto mode setup](#auto-mode-setup).

## Installing

Clone this repo somewhere on your machine:

```bash
git clone <bishop-repo-url> ~/code/bishop
```

Then start Claude Code in your project, pointing it at the plugin:

```bash
cd ~/code/<your-project>
claude --plugin-dir ~/code/bishop
```

The skills are now available in that session. To update the plugin, `git pull` in the clone.

## Using the skills

### Plan a feature: `feature-planning`

**Start it** from the repo (or, for a feature spanning repos, the folder that holds them side by side):

> let's plan the CSV export feature into tickets in the Reporting project

**Give it:**

- A detailed brief: what the feature should achieve, who it's for, and why.
- Any supporting material: docs, files, URLs, Linear issues, prototypes, Figma links, meeting notes.
- The Linear project the tickets go in.

**What happens:** it reads everything, investigates the codebase, and asks you feature-level questions. It then proposes a breakdown into vertical-slice tickets, fleshes each one out with you one at a time, and designs the feature's architecture with you (following the style guide, with diagrams). Last, it reviews the whole set with you. Nothing is written to Linear until you approve it.

**You get:** in the Linear project, the tickets (with blocked-by links and a `stack:*` label each), a feature document and an architecture document. It also creates an epic branch in each repo on GitHub. It finishes with a table of tickets and a suggestion of which to start with.

### Work a ticket with you: `ticket-workflow`

**Start it** from the ticket's repo by naming the ticket:

> let's work on ENG-1234

**What happens:** it reads the ticket, investigates the code, and agrees a plan with you before writing anything. The decision log is posted to the ticket. It then builds the ticket in small slices on a ticket branch: a failing test for you to review, the code for you to review, then a commit. Last, it runs the quality gate (tests, linters, mutation testing, code review, style guide) and checks the result against the ticket.

**You get:** a final comment on the ticket recording what shipped, the before and after metrics, review findings and deployment tasks. With your approval, it pushes the branch and opens a PR.

### Work a project's tickets automatically: auto mode

Auto mode needs a one-off setup first: see [Auto mode setup](#auto-mode-setup).

1. **Release tickets** to agents in Linear: move each to Todo and add the `agent:claimable` label.
2. **Start the orchestrator** from the folder that holds the project's repos (or the repo itself, for a single-repo project):

   ```bash
   cd ~/code/<client>
   claude --plugin-dir ~/code/bishop --settings ~/code/bishop/settings/orchestrator.json
   ```

3. **Run it on a loop:**

   ```
   /loop 5m /bishop:orchestrate "<Linear project name>"
   ```

**What happens:** each tick, the orchestrator starts an agent for each released ticket (two at a time by default), each in its own git worktree. Each agent follows `ticket-workflow` without you, and stops only to have its plan approved, to ask a question that needs a decision, or when a quality check still fails after two retries.

**You work from Linear:** filter the project by the `agent:*` labels to see what needs you, and reply in the ticket's comments. Each finished ticket becomes a PR for you to review and merge. The loop stops by itself when every ticket is done, and offers to review the whole epic.

To watch agents work, run `~/code/bishop/bin/agent-status` in another terminal, or use the [menu bar app](#menu-bar-app-macos).

**BAU projects** (`BAU` in the project name) are long-lived projects of small maintenance tickets. They're worked in batches instead: each start of the orchestrator opens a dated epic branch, such as `epic/shop_bau_2026-12-09`, and the loop stops when that batch's tickets are done. See [BAU projects](#bau-projects).

### Other skills

- **`statement-of-work`**: "write a statement of work for the Reporting project". It asks for the fee, VAT, payment terms, people and dates, and takes the scope from the Linear project. See [Statement of Work](#statement-of-work).
- **`react-native-upgrade`**: "upgrade this app to Expo SDK 54". It works one SDK at a time, with a commit after each. See [React Native upgrades](#react-native-upgrades).

---

# Further details

The rest of this README covers how the plugin works in more depth, the full auto mode setup, and where everything lives.

## How it works

Bishop reads the ticket, investigates the code, clarifies the approach before writing anything, implements in small reviewed TDD batches (on a per-ticket branch, with a commit after each reviewed slice), then runs a quality gate (tests, linters, mutation testing, style guide, code review) and a correctness-vs-ticket check before calling it done.

The workflow is the same whatever the project is built with; each tech stack brings its own style guide, quality tools and environment from `stacks/`. Ruby on Rails and React Native (Expo) are supported today. Each ticket is worked in one stack, chosen from its `stack:*` label in Linear or detected from the repo.

Before that, it can also help plan a new feature: give it a detailed brief plus any supporting material (docs, files, prototypes, meeting notes), and it investigates the codebase, proposes vertical-slice tickets, fleshes them out with you one at a time, designs the feature's architecture with you (following the style guide, with diagrams), and creates it all in a Linear project — ready to work one by one or in parallel.

Tickets can be worked interactively, with a developer reviewing each step, or in **auto mode**: an orchestrator works through a Linear project's released tickets with headless agents in parallel, one git worktree per ticket, kept apart as its stack needs (for Rails, its own databases). The agent stops for a developer only to approve its plan, when something genuinely needs a decision, or when a quality check still fails after two retries. It then opens a PR for review. Linear is the dashboard: ticket statuses and an `agent` label group show where every ticket is and which ones need a developer.

See `skills/feature-planning/SKILL.md` and `skills/ticket-workflow/SKILL.md` for the full workflows.

### Statement of Work

Once a feature is planned, it can write the client's Statement of Work: it asks for the fee, VAT, payment terms, people and dates, takes the scope and exclusions from the Linear project, and publishes a Kyan-branded SoW as a Design artifact of A4 pages, ready to export to PDF. The page breaks fall between sections and are chosen by measuring the content. See `skills/statement-of-work/SKILL.md`.

### React Native upgrades

It also upgrades Expo / React Native apps: one SDK hop at a time with a checkpoint commit after each, guided by the project's own `docs/upgrades/` history and a shared list of gotchas from past upgrades. Each upgrade writes its own record and adds what it learned to that shared list. See `skills/react-native-upgrade/SKILL.md`.

## Auto mode setup

Everything auto mode needs, once per machine, Linear team and project. The orchestrator's preflight check verifies the project items before it starts any work, and reports anything missing with instructions.

### Your machine

- [ ] **Docker** is running (Docker Desktop, OrbStack, or similar), for Rails projects.
- [ ] **GitHub CLI** (`gh`) is installed and signed in with push access to the project's repo: `gh auth status`.
- [ ] **Claude Code** is signed in. Every agent runs under your account, so with a Claude plan, auto mode uses your plan's usage limits, and running agents in parallel uses them up faster.
- [ ] **The Linear connector** is connected in Claude Code: `claude mcp list` shows Linear as connected.

### Your Linear team

- [ ] **Statuses**: Todo, In Progress, In Review, **QA**, Done, and **Rejected**. QA and Rejected usually need adding.
- [ ] **GitHub integration** connected for the project's repo, with these automations (team settings → Issue statuses & automations):
  - PR opened → **In Review**
  - PR merged into `epic/*` → **QA** (a branch-specific rule)
- [ ] **The `agent` label group**: preflight creates it if it's missing.

Linear links a PR to its ticket from the ticket ID in the branch name (`ENG-123_add_export`), so no extra setup is needed for that.

### Your project's repo

- [ ] **Test and quality tools** for the project's stack, per its `quality-gates.md`. For Rails, in the Gemfile: RSpec or Minitest, RuboCop, RubyCritic, and Evilution. For React Native, in `package.json`: Jest with `jest-expo`, React Native Testing Library, TypeScript, ESLint and Prettier.
- [ ] **Node** (React Native): the machine switches Node per directory from each project's `.nvmrc`, in every shell, not just interactive ones. With mise, see "Node versions" in `stacks/react-native/environment.md`.
- [ ] **Per-worker databases** (Rails): each environment has one database, and its name can be changed per worker, either through an environment variable read in `config/database.yml` or by `DATABASE_URL`. See `stacks/rails/environment.md`.
- [ ] **Shared services written by tests** (Rails) can be separated per worker. For example, search index names can take a per-worker suffix. Otherwise the project runs one agent at a time. See `stacks/rails/environment.md`.
- [ ] **Recommended**: in the repo's GitHub settings, "Automatically delete head branches", so merged ticket branches clean themselves up.

## Auto mode in detail

### Planning for auto mode

Run `feature-planning` from the client folder that holds the project's repos (or from inside the repo, for a single-repo feature). It creates the Linear project, the feature document and its epic branch, the architecture document, and the tickets. Auto mode won't start on a project without an architecture document, because agents working in parallel build against it; for a project planned before that existed, ask `feature-planning` to add one. Tickets are created without the `agent:claimable` label: a developer releases each one to agents by moving it to Todo and adding `agent:claimable`.

### Running auto mode

From the client folder that holds the project's repos side by side (a project can span repos, such as a Rails backend and a React Native app), or from the repo's own checkout for a single-repo project:

```bash
cd ~/code/<client>
claude --plugin-dir /path/to/bishop --settings /path/to/bishop/settings/orchestrator.json
```

```
/loop 5m /bishop:orchestrate "<Linear project name>"
```

Add `max_workers: <n>` after the project name to change how many agents run at once (default 2). The first tick runs preflight and asks you to confirm the Linear GitHub automation, then asks whether to run mutation testing; after that, keep the session open and work from Linear. As tickets merge, the orchestrator adds each one's deployment tasks (migrations, rake tasks, anything else to run at deploy time) to the **Deployment tasks** section of the feature document, without duplicates, so the list is ready when you deploy the epic. Filter the project by the `agent:awaiting-approval`, `agent:needs-input`, `agent:gate-failed` and `agent:error` labels, plus the In Review status, to see what needs you.

**Mutation testing is optional.** It's usually the slowest check, so each time you start the loop, the first tick asks whether to run it (yes by default). Your answer applies to every ticket claimed until you stop the loop, and to the epic review. Tickets already in progress keep the setting they were claimed with. So you can work one batch of tickets with mutation testing, then stop the loop, start it again, and work the next batch without. To skip the question, add `mutation: on` or `mutation: off` after the project name. PRs from tickets without it say the mutation score was skipped.

To see where each running agent is (its phase, slice, or quality check), run this in another terminal. It refreshes itself every 10 seconds, and flags an agent that has logged nothing for 20 minutes as `quiet`:

```bash
/path/to/bishop/bin/agent-status        # all projects; or pass one project's folder under ~/.bishop/projects
```

### Merging the epic and resolving conflicts

Each agent merges the latest epic into its branch before it starts implementing, so it builds on tickets that merged while its plan waited for approval. Agents always merge, never rebase, so nothing is force-pushed.

If a ticket's PR stops merging cleanly because another ticket merged first, the orchestrator resumes that ticket's agent to merge the epic into its branch and resolve the conflicts, keeping both tickets' changes. It re-runs the tests, pushes, and comments on the ticket with how each file was resolved. It parks with `agent:needs-input` instead when a conflict needs a decision.

### When the project is finished

The orchestrator stops its loop by itself once every ticket in the project is in QA, Done or Canceled and its worktrees and databases are cleaned up. If a ticket is rejected after that, start it again.

When it stops, it offers to **review the whole epic**. Each ticket's PR was reviewed alone, so this looks for what only shows across tickets. It runs the `code-review` skill at `xhigh` effort over the epic's full diff in each repo, plus, for a project spanning repos, a check that the app's API calls match what the backend built and the architecture's API contract. When the epic changes UI, it also does a **visual pass**: an agent captures every screen and state the epic touches, compares each with its design, and looks for components built more than once. With no designs, it only looks for duplicates. You decide anything the design doesn't settle, or send it to the designer. Then it shows you the findings with a recommendation for each. By default the recommended ones are fixed: an agent fixes them test first in a worktree, runs the quality gate, and the orchestrator pushes the commits straight onto the epic branch (fast-forward only). You can instead fix all of them, pick which to fix, or defer them, recording deferred findings as unreleased Linear tickets, in the feature document, or not at all. To review an epic at another time, run `/bishop:orchestrate "<Linear project name>" review`, or add `design` at the end for the visual pass alone.

### BAU projects

A Linear project with `BAU` as a whole word in its name is a long-lived home for small maintenance tickets and enhancements. It never finishes, so instead of one epic, its released tickets are worked in **batches**:

- **No planning needed.** It has no feature or architecture document. Preflight creates a short **BAU document** in the project, holding its `Stacks:` line and a record of each batch.
- **Each batch has its own epic branch**, `epic/<project>_<YYYY-MM-DD>`, named from the day it opened (with `_2` for a second batch on the same day). The orchestrator opens a batch when it first claims a ticket, and tickets released while it's open join it.
- **A batch finishes** when its tickets are all in QA, Done or Canceled and nothing claimable is left. The loop then stops and offers an epic review of the batch. Merge the batch's epic into the root branch as usual; the next start of the orchestrator opens a new batch, and preflight warns if the previous one hasn't been merged yet.
- **Deployment tasks** are listed per batch in the BAU document, under the batch's branch name.
- **Interactive tickets** in a BAU project build on the open batch's epic, or on the root branch when no batch is open.

See "BAU projects" in `references/git.md` and "BAU document" in `references/ticket-template.md`.

### Menu bar app (macOS)

`apps/menubar` is a small menu bar app with the same view as `bin/agent-status`, plus what's waiting on you in Linear. Build it with `apps/menubar/build.sh` (needs Xcode or its command line tools), copy `build/Agent Status.app` to `/Applications`, and open it.

- **The icon** is a dot with how many tickets need you beside it: **red** when something needs you (a plan to approve, a question, a failed gate, an agent error, or a PR to review), **amber** when something looks stuck (an agent quiet for 20 minutes, or an orchestrator that hasn't ticked for 15), **green** while agents are working, and **grey** otherwise.
- **Click it** for every ticket the agents hold, grouped by project and most urgent first: the ticket, why it needs you, its latest progress line, an estimated progress bar from its phase (split into one segment per slice once implementation starts), how long a running agent has been in its current phase, and buttons that open the ticket in Linear, its PR once there is one, and its worktree. The button that answers why a ticket needs you is filled in. A small animated robot beside each ticket acts out what its agent is doing: reading, planning, building, checking, raising a hand for you, celebrating a PR, stuck or asleep (still when Reduce motion is on). Click a row for its last five progress lines. A folded **Done today** section lists the tickets moved to QA or Done today, with their Linear and PR links.
- **`AgentStatus --snapshot panel.png [--dark] [--root <dir>]`** saves the panel as an image, for checking a UI change without opening the menu.
- **Notifications** when a ticket turns red or an agent goes quiet; clicking one opens the ticket, or the PR when it's ready for review.

It only reads files under `~/.bishop`: each worker's `progress.md`, and the `status.json` the orchestrator writes every tick with labels, statuses and links. It never calls Linear or changes anything. `AgentStatus --print` (the binary inside the app) prints the same view in the terminal.

## What's in here

- `skills/feature-planning/SKILL.md` — breaks a new feature down into Linear tickets (with blocked-by relations, a feature document, and an architecture document in the project).
- `skills/ticket-workflow/SKILL.md` — the staged workflow for working a single ticket.
- `skills/statement-of-work/SKILL.md` — writes a client-facing Statement of Work for a planned Linear project and publishes it as a Design artifact.
- `references/statement-of-work/sow-template.dc.html` — the Kyan SoW layout the skill fills in (one A4 Design board).
- `agents/correctness-checker.md` — subagent that checks the final diff against the original ticket and decision log. Runs on Opus at high effort.
- `agents/design-checker.md` — subagent that compares a finished UI change with its design and lists every difference. Any left after two rounds of fixes blocks the ticket until the developer or designer decides. Runs on Opus at high effort.
- `references/design.md` — how tickets follow their designs, for every stack: reading exact values, assets, the plan's Design section, and the design check. Skipped for projects with no designs.
- `agents/code-review-runner.md` — subagent that runs the built-in `code-review` skill against the diff. Also runs on Opus at high effort, so review quality doesn't depend on the main session's model.
- `stacks/` — everything specific to a tech stack, one folder per stack, so the workflows themselves don't depend on one. `stacks/README.md` lists the supported stacks, what each must provide, and how to add one.
- `references/stack-selection.md` — how each ticket's stack is chosen (its `stack:*` label, the feature document's `Stacks:` line, or detection) and announced.
- `stacks/rails/` and `stacks/react-native/` — each stack's detection and delivery rules (`stack.md`), style guide, quality tools and environment.
- `stacks/rails/style-guide.md` — the Rails style guide this workflow enforces, applied the same way across every project. Seeded from thoughtbot's Rails AI rules, edited to taste. Tune it whenever code review surfaces a preference that isn't written down yet — that's how review overhead goes down over time.
- `references/quality-gates.md` — how the quality gate is judged: baseline vs after, and when each check runs.
- `stacks/rails/quality-gates.md` — the Rails tools: exact commands and how to read each one's output.
- `stacks/rails/environment.md` — detecting the Docker Compose setup and wrapping every command to run inside the container, including the per-worker container and databases used in auto mode.
- `references/ticket-template.md` — the ticket and feature document structure `feature-planning` writes, and what makes a ticket a good single slice.
- `references/architecture.md` — the feature's architecture document: what it settles, how it's built from the style guide, its Mermaid diagrams, and how tickets follow it.
- `references/git.md` — the epic branch, ticket branches (`<TICKET-ID>_brief_summary`), per-slice commits, pushing, and opening the PR. Merging stays with the developer.
- `skills/react-native-upgrade/SKILL.md` — upgrades an Expo / React Native app's SDK and libraries, hop by hop, then writes an upgrade record.
- `references/react-native-upgrade/gotchas.md` — breakages from past upgrades that any app could hit, indexed by SDK. Every upgrade reads it, and adds what it learns.
- `references/react-native-upgrade/upgrade-record-template.md` — the format of the `docs/upgrades/` record each upgrade leaves in the project.
- `references/agent-status.md` — auto mode's Linear statuses and `agent` labels: what each means, who sets it, and how a developer responds.
- `references/escalation.md` — when an auto mode agent stops for a developer, and what its Linear comments contain.
- `skills/orchestrate/SKILL.md` — auto mode's orchestrator: claims released tickets, starts and resumes agents, and cleans up after merge. Run on a loop.
- `references/preflight.md` — the checks the orchestrator runs on a project before starting any work.
- `settings/worker.json` — permissions and sandbox rules for headless auto mode agents.
- `settings/orchestrator.json` — permissions for the orchestrator's session.
- `bin/start-worker` — starts or resumes one auto mode agent in the background.
- `references/epic-review.md` — the optional code review of a repo's whole epic once its stack's tickets have all merged, and how its findings get fixed.
- `references/visual-pass.md` — the epic review's comparison of every screen with its design, and its search for duplicate components.
- `bin/wait-for-worker` — waits for one auto mode agent to exit (used by the epic review).
- `bin/agent-status` — a live view of where each auto mode agent is, from the progress logs they keep.
- `apps/menubar/` — a macOS menu bar app showing the same, with Linear status, notifications and links.

## Iterating on the plugin

Edits to `SKILL.md` files and agents aren't picked up by a running session: run `/reload-plugins` to reload skills, agents, hooks, and MCP/LSP servers without restarting. Reference files, the style guide, and `settings/worker.json` are read from disk each time they're used, so edits to them apply straight away.
