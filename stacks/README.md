# Stacks

The workflows in this plugin are the same whatever a project is built with: Linear, the plan gate, small TDD slices, the quality gate, the correctness check, and auto mode. What differs between tech stacks lives here, one folder per stack. A workflow never names a stack's tools; it reads them from the stack's files.

Each ticket is worked in exactly one stack, chosen per [`references/stack-selection.md`](../references/stack-selection.md).

## Supported stacks

| Stack | ID | Folder |
|---|---|---|
| Ruby on Rails | `rails` | [`rails/`](./rails/) |
| React Native (Expo) | `react-native` | [`react-native/`](./react-native/) |

## What a stack provides

A folder named after the stack's ID — lowercase, hyphenated (`rails`, `react-native`) — holding four files. Each must have the sections listed, under these headings, because the workflows refer to them by name. [`rails/`](./rails/) is the worked example.

### `stack.md` — identity, and what the stack changes in planning and delivery

- **ID** — its Linear label `stack:<id>` and its name in a feature document's `Stacks:` line.
- **Layer** — `backend` (serves an API) or `app` (calls one). In auto mode, a project's backend tickets are all finished before its app tickets are claimed (rule 5 in `references/agent-status.md`).
- **Detection** — the files and contents that identify a repo as this stack, specific enough that a repo of another stack never matches. Used by `references/stack-selection.md`.
- **Sensitive changes** — what needs a developer's say-so when the plan didn't include it (escalation trigger 4), on top of the ones every stack shares.
- **Deployment tasks** — what counts as a deploy-time step, how each is written, what comes first, and how Phase 8 checks the list against the diff.
- **Architecture** — the style guide sections the architecture document walks and what each decides, the stack's shared files, the diagrams that usually apply, and example components. Used by `references/architecture.md`.

### `style-guide.md` — what good code looks like

Applied while implementing, walked as a checklist in the quality gate, and the starting point for a feature's architecture. Seed it from a respected source, then tune it as reviews surface preferences. End it with a **Quality gate philosophy** section pointing at `references/quality-gates.md`.

### `quality-gates.md` — the stack's tools

How the gate is judged is generic, in [`references/quality-gates.md`](../references/quality-gates.md). This file holds:

- **Checks** — a table of the tools: kind (must pass, baseline-compared, or mutation), what's recorded, and when each is clean.
- **Metrics** — the lines the results take in the final comment and the PR body.
- **Preflight check** — the auto mode check that every tool is installed.
- **Tool detection**, **Baseline capture**, and **After implementation** — the exact commands and how to read each one's output.

### `environment.md` — where and how commands run

- **Detect the setup** — how Phase 2 works out where commands run (on the host, in a container) and how to wrap them.
- For auto mode, under **Worker mode**: how parallel workers are kept apart, then:
  - **Preflight checks** — what preflight verifies about the environment, and the **smoke test command** run by a headless agent;
  - **Project state** — what preflight records in `project.md`;
  - **At claim** — setup after a worker's worktree is created;
  - **Worker prompt** — the block the orchestrator adds to a worker's prompt;
  - **Cleaning up** — what's undone once the ticket reaches QA or Done.

### Optional: Screenshots

A stack that can capture its UI adds a **Screenshots** section to two files, per [`references/screenshots.md`](../references/screenshots.md). Without them, its tickets have no screenshots.

- In `stack.md`:
  - **UI paths**: the files whose changes count as UI.
  - **Targets**: each target, with its views and their sizes.
  - **When not to capture**: changes that can't be captured, if any.
- In `environment.md`:
  - **Setup**: each target's one-off setup, saying which parts change the project.
  - **Readiness check**: the commands that tell whether a target can capture now.
  - **Capture**: how a journey becomes images in the media folder.
  - **Worker mode**: what keeps parallel captures apart.

### Optional: Design

A stack with a UI adds a **Design** section to `stack.md`, per [`references/design.md`](../references/design.md). It says where the stack's visual values live, and what to follow to find the value that's really rendered. The design check itself is the same for every stack.

### Optional: Web guidance

A stack whose tickets build web UI (HTML, CSS, browser JavaScript) adds a **Web guidance** section to `stack.md`, per [`references/web-guidance.md`](../references/web-guidance.md). Without it, its tickets don't use web guidance; a stack that isn't web UI can say so in a section of its own, as React Native does, so the skill isn't picked up by mistake.

- **Web paths**: the files whose changes count as web UI.
- **Adapting the guides**: where the stack puts markup, scripts and styles, and what counts as a new dependency.
- **Testing**: what the stack's tests can and can't check of what the browser does.

## Adding a stack

1. Create `stacks/<id>/` with the four files above, every section filled in.
2. Add it to the table above.
3. Nothing else: stack selection finds the new folder, and preflight and `feature-planning` create its `stack:<id>` label in Linear the first time it's needed.
