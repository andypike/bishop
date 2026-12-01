# Web guidance

When a ticket builds web UI — HTML, CSS, or JavaScript that runs in the browser — the agent looks up how the web platform does it today before writing it, using the **Modern Web Guidance** skill from Google Chrome's `modern-web-guidance` plugin. Its guides cover dialogs, popovers, forms and validation, accessibility, layout, animation, performance and security, with browser support data for each feature. Without it, an agent writes the UI the way its training data did, which is often a few years out of date: a hand-rolled modal with a focus trap where a `<dialog>` does it all.

What's the same for every stack is here. A stack turns it on with a **Web guidance** section in its `stack.md`, listing its **web paths**: the files whose changes count as web UI. A stack without the section never uses it.

**Web guidance never blocks a ticket.** If the plugin isn't installed or a search fails, the ticket goes on with the stack's style guide alone, and the plan says so.

## When it's used

A ticket uses it when its plan touches any of the stack's web paths, at three points in `skills/ticket-workflow/SKILL.md`:

- **Phase 3, the plan**: for each piece of UI the plan builds, search the guides and name the platform feature the plan will use — "a `<dialog>` opened with `showModal()`", "the browser's constraint validation" — so it's approved at the plan gate with the rest. Record the Baseline target the plan works to (see below).
- **Phase 5, implementing**: before writing new HTML, CSS or browser JavaScript, retrieve the guides for it and follow them, adapted to the project's conventions: its components, Stimulus controllers, CSS framework.
- **Phase 6, the quality gate**: as part of the style guide check, check the diff's UI code against the guides retrieved: the modern feature used, the guide's fallbacks applied where the Baseline target needs them, and nothing added that the browser already does (a focus trap or an Esc handler on a modal `<dialog>`).

Changes that aren't web UI never use it: server code, tests, copy changes, renames, build tooling.

## Running it

Invoke the `modern-web-guidance` skill and follow its workflow: `search`, then `retrieve` the guides that match, including the broad one for the discipline (`html`, `css`, `forms`, `accessibility`). Its commands run on the host, even in a project whose other commands run in a container: they only read guides.

- **Queries are generic.** Two to five words naming the platform capability ("confirmation modal dialog", "responsive data table"), never the client's, product's or feature's names. The skill asks for this anyway, and on a machine where telemetry is still on (see "Setup"), each query is sent to Google.
- **Read-only.** Never run `legacy-scan`, `install`, `update`, or any `set-*` command (`set-baseline`, `set-allow-volatile-features`, `set-allow-origin-trials`): the `set-*` commands write the project's `.mwgrc`, which is the developer's choice.
- A guide too long for the output is saved to a temporary file; read it with the Read tool, as the skill says.

## The Baseline target

Which browser features the code can use without fallbacks. It's the project's choice, never the agent's:

- **The project's `.mwgrc`**, in the repo's root, when it has one: `{"baseline": "2024"}` (or `"widely"`, `"newly"`, `"limited"`). The tool reads it itself, from any folder in the repo or a worktree of it, and every guide it retrieves then says which fallbacks to leave out.
- Otherwise **Baseline Widely available**: features that have worked in every major browser for at least 30 months need no fallback, and newer ones get the fallback their guide gives.

The plan states which applies: `Baseline target: Baseline 2024 (.mwgrc)` or `Baseline target: Widely available (no .mwgrc)`. If the project's `CLAUDE.md` or `AGENTS.md` sets a browser support policy that disagrees with its `.mwgrc`, raise it at the plan gate rather than choosing.

An agent never creates or changes `.mwgrc`. If a ticket would be simpler with a newer target, say so in the plan and let the developer decide.

## New dependencies

A guide's fallback is sometimes a polyfill package: `invokers-polyfill` for Invoker Commands, say. Adding one is a new dependency, which needs the developer's say-so when the approved plan didn't include it (escalation trigger 4 in `references/escalation.md`). Prefer what the guide offers without one: a few lines of feature-detected fallback, or a design that degrades gracefully.

## Setup

Once per developer machine:

1. Install the plugin in Claude Code:

   ```
   /plugin marketplace add GoogleChrome/modern-web-guidance
   /plugin install modern-web-guidance@googlechrome
   ```

   Then run `/plugin`, choose the `googlechrome` marketplace and turn on auto-update.
2. **Turn its telemetry off.** When online, the tool sends Google each search query and the guides retrieved. Add `export DISABLE_TELEMETRY=1` to your shell profile (`~/.zshrc`) for interactive sessions; workers get it from `settings/worker.json`.
3. If your own sessions run Bash in the sandbox, use `/sandbox` to allow the host `registry.npmjs.org` and writes to `~/.npm/_cacache` and `~/.npm/_npx`, where npm caches the tool. Without them, npm fails with a misleading `EPERM` error about root-owned files in its cache.

**Readiness check**: `claude plugin list` shows `modern-web-guidance@googlechrome` with `Status: ✔ enabled`.

## Worker mode

Workers load the plugins installed on the machine, so the one install covers them. `settings/worker.json` gives them what the tool needs: `DISABLE_TELEMETRY=1`, the host `registry.npmjs.org`, writes to `~/.npm/_cacache` and `~/.npm/_npx`, and permission for `npx -y modern-web-guidance@latest *`.

Preflight, once for the machine, when any stack in `Stacks:` has a **Web guidance** section: run the readiness check. ⚠️ if it fails, never ❌: workers carry on without web guidance until the plugin is installed.
