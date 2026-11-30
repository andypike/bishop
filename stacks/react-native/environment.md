# Running commands in a React Native project

Everything runs **on the host**, from the repo root, with the Node version and package manager the project pins. There's no container and no database: the test suite mocks the API and native modules, so it needs nothing running.

## Detect the setup (part of Phase 2 — Investigation)

1. **Package manager** — from the lockfile: `yarn.lock` → Yarn, `package-lock.json` → npm, `pnpm-lock.yaml` → pnpm, `bun.lock` / `bun.lockb` → Bun. A `packageManager` field in `package.json` pins its version. Use it for every install and script; never mix managers, or the lockfile changes under you.
2. **Node** — run `node -v` from the repo root and compare it with `.nvmrc` (or `engines.node` in `package.json`). The developer's machine is expected to pick the version per directory from `.nvmrc` (see [Node versions](#node-versions)). If the major version differs, stop and tell the developer: a different Node can resolve different packages and change test results.
3. **Commands** — read `package.json` scripts and any `justfile` / `Makefile` for the project's test, lint, typecheck and format commands, and use those. Note what each covers: lint and format scripts often only cover `app/` and `App.tsx`, not test helpers outside it.
4. **Dependencies installed** — `node_modules` exists and matches the lockfile. If it doesn't, ask before installing.

## Node versions

Each project pins its Node version in `.nvmrc`, and different projects pin different versions. The machine has to switch per directory, for every process — including the non-interactive shells Claude Code and auto mode's headless workers run commands in, where a shell prompt hook never fires. [mise](https://mise.jdx.dev) does this from the `.nvmrc` files projects already have, without adding anything to them:

```bash
mise settings add idiomatic_version_file_enable_tools node   # read .nvmrc
mise use -g node@24                                          # default where there's no .nvmrc
echo 'export PATH="$HOME/.local/share/mise/shims:$PATH"' >> ~/.zshenv   # shims for every shell
```

If a shell file also runs `mise activate` (usually `~/.zshrc`), it takes the shims off `PATH` again, and its prompt hook never runs in a non-interactive shell, so Node is missing there. Activate with shims in non-interactive shells instead:

```bash
# ~/.zshrc, in place of: eval "$(mise activate zsh)"
if [[ -o interactive ]]; then eval "$(mise activate zsh)"; else eval "$(mise activate zsh --shims)"; fi
```

Check from Claude Code: `command -v node npx` should print two paths.

The shims pick the version from the directory each command runs in, so each worker gets its own worktree's version. Yarn and pnpm come from corepack: run `corepack enable` and `mise reshim` once per Node version. Don't run nvm alongside: whichever puts its Node first on `PATH` wins.

## Gotchas

- **Environment variables in tests.** Some projects inline `process.env` values into the code at transform time (a Babel plugin such as `transform-inline-environment-variables`), and Jest caches the transformed files. A test that reads one then depends on the shell it ran from — the developer's `.env`, loaded by direnv, for example. CI runs without a `.env`, so a test must set any variable it relies on itself; one that passes only with the local `.env` is a bug to fix, not to work around.
- **Shared caches.** Never run cache-reset commands (`just reset-caches`, `expo start --clear`, deleting `$TMPDIR/metro-*` or `$TMPDIR/haste-map-*`) — other sessions and workers may be using them.
- **Nothing that builds or publishes.** No `expo start`, `expo run:*`, `expo prebuild`, `eas build`, `eas update` or `eas submit`, and no project recipes that wrap them. Builds and updates belong to the developer (see "Deployment tasks" in `stack.md`). `settings/worker.json` denies the EAS commands to workers. The one exception is screenshots: `rn-capture` starts its own Metro and stops it when it's done (see "Screenshots" below). Never start Metro any other way.
- **Run from the repo root.** Some test suites shell out with paths relative to the working directory.

## Screenshots

How the `ios` target captures a journey, per [`references/screenshots.md`](../../references/screenshots.md). The journey is a [Maestro](https://maestro.dev) flow, written for the ticket and never committed. It drives the project's **development build** on an iOS simulator kept for screenshots, signed in to staging, with the JavaScript served by a Metro started from the checkout being captured.

`rn-capture`, in this plugin's `bin/`, does the running. It's on the Bash tool's `PATH` while the plugin is enabled, so run it by name; workers' settings allow it, outside the sandbox, only by that name. For one journey, it:

1. takes the simulator's lock, so captures never overlap (it waits up to 15 minutes for another one);
2. starts Metro from the checkout, on the port it's given;
3. fixes the status bar at 9:41 with a full battery, and checks the simulator's screen is updating;
4. opens the development build on that Metro, and waits until the screen stops changing;
5. runs the flow, and copies its screenshots into the output folder;
6. then, whatever happened, stops Metro, clears the status bar and releases the lock.

The examples use a fictitious app, `com.example.shop`, and ticket ENG-123.

### Setup

Parts 1 to 4 change only the developer's machine. Part 5 changes the project, so the developer adds it, or approves the agent adding it as its own commit.

**1. Maestro**, which needs Java 17 or newer:

```bash
brew install openjdk@17
brew tap mobile-dev-inc/tap
brew install mobile-dev-inc/tap/maestro
maestro --version
```

**2. A simulator for screenshots**, named `Screenshots`, kept apart from the one the developer works in. A capture reopens the app on its own Metro and leaves it disconnected when it stops, which would interrupt the developer's own session. Any current iPhone will do: `xcrun simctl list devicetypes` lists them.

```bash
xcrun simctl create Screenshots "iPhone 17 Pro"   # prints the new simulator's UDID
xcrun simctl boot <udid>
```

Run it **headless**: booted with `simctl`, without the Simulator app. A Simulator window that's open but hidden behind other windows can stop drawing, and its screenshots then show an old frame; `rn-capture` checks for this and fails. If the Simulator app has to be open, keep the window visible. Quitting the Simulator app shuts down its simulators, so boot this one again afterwards.

**3. The development build**, installed on the new simulator. Copy it from a simulator that already has it:

```bash
xcrun simctl install <udid> "$(xcrun simctl get_app_container <other udid> com.example.shop app)"
```

Or install it the way the developer usually does (Expo Orbit, or a build from EAS). A capture can't run native changes, so after a new build, install it here too.

**4. Signed in to staging.** Journeys show the staging data for whoever is signed in, so pick an account with the data screens need. Signing in needs the simulator on screen, once:

```bash
open -a Simulator --args -CurrentDeviceUDID <udid>
```

Start Metro from the checkout the usual way, open the app, sign in to staging, then stop Metro, quit the Simulator app, and boot the simulator headless again (`xcrun simctl boot <udid>`). The sign-in stays in the app's data.

**5. A switch in the app's entry file** (usually `App.tsx`), off unless a capture turns it on. It hides the development build's warning toasts and its floating tools button, which would otherwise appear in screenshots:

```ts
import { LogBox } from "react-native"

// Screenshots for pull requests: nothing from the development build over the app.
if (__DEV__ && process.env.EXPO_PUBLIC_SCREENSHOTS) {
  LogBox.ignoreAllLogs()
  require("expo-dev-client").setToolsButtonVisible(false)
}
```

`rn-capture` sets `EXPO_PUBLIC_SCREENSHOTS=1` for its Metro only; the developer's own Metro never does, and `__DEV__` keeps it out of release builds.

### Readiness check

The `ios` target is ready when:

1. `maestro --version` prints a version.
2. A simulator named `Screenshots` exists and is booted. `xcrun simctl list devices` shows it as `Screenshots (<udid>) (Booted)`. When it's there but shut down, booting it (`xcrun simctl boot <udid>`) is part of setting up, not a project change.
3. The development build is installed on it. The bundle identifier is `ios.bundleIdentifier` in `npx expo config --type public --json`; this should print a path:
   ```bash
   xcrun simctl get_app_container <udid> com.example.shop
   ```
4. The app's entry file has the `EXPO_PUBLIC_SCREENSHOTS` switch.

Whether it's signed in to staging can't be checked in advance. A journey that lands on a sign-in screen fails at its first step, and its skip line says so.

### Capture

1. **Write the journey** as a Maestro flow in the ticket's folder, never in the repo: `$TMPDIR/<TICKET-ID>/journey.yaml` in interactive mode, `<state dir>/journey.yaml` in auto mode.

   ```yaml
   # One-off screenshots for ENG-123. Not committed.
   appId: com.example.shop
   ---
   - tapOn: "Orders"                  # go to a known screen first
   - extendedWaitUntil:
       visible: "Your orders"
       timeout: 20000
   - extendedWaitUntil:
       notVisible:
         id: "loading-indicator"
       timeout: 20000
   - waitForAnimationToEnd:
       timeout: 10000
   - takeScreenshot: 01-orders-ios
   - tapOn: "Order #1001.*"
   - tapOn: "Export"
   - extendedWaitUntil:
       visible: "Choose a format"
       timeout: 20000
   - waitForAnimationToEnd:
       timeout: 10000
   - takeScreenshot: 03-export-sheet-ios
   ```

   - **`appId`** is the bundle identifier.
   - **Don't launch or stop the app.** `rn-capture` has opened it, and waited for it to settle, before the flow starts.
   - **Go to a known screen first.** An app can reopen on the screen it was last on, or on whichever tab it starts with, so the first step taps the tab or menu item the journey starts from.
   - **Wait for each screen before capturing it**: `extendedWaitUntil` something only that screen shows, then wait for any loading indicator to go, then `waitForAnimationToEnd`. Maestro reads the screen's accessibility labels, not its pixels, so a label can be there before it's drawn.
   - **Match the way Maestro does.** A text selector is a regular expression that must match a whole label: `"Order #1001.*"`, not `"Order #1001"`, when the label goes on. Prefer the project's `testID`s (`id:`) where it has them. To see the labels on screen, run `maestro --udid <udid> hierarchy` while the app is open.
   - **Close what the journey opens**, such as a sheet or a dialog, before going on, unless the next step is inside it.
   - **Name each screenshot** `<nn>-<step>-ios`, as `rn-capture` keeps Maestro's names.
   - **The before run** uses the same flow, minus the steps the base code can't reach (a new screen, or a button the ticket adds). Those steps are recorded as new.

2. **Run it**, outside the sandbox, from anywhere:

   ```bash
   rn-capture <checkout> <port> <simulator UDID> $TMPDIR/ENG-123/journey.yaml <media>/before [<env file>]
   ```

   - **`<checkout>`**: the repo checkout at the code to capture. Metro serves whatever is checked out there, and reads its `.env`, so the app talks to staging.
   - **`<port>`**: in interactive mode, 8090, or the next free port, since the developer's own Metro usually has 8081. A worker uses the port in its prompt.
   - **`<env file>`**, only when the checkout has no `.env` of its own (a worker's worktree): `rn-capture` copies it in as `.env` for Metro, and deletes it when the capture ends.
   - **`<media>/before`** or **`<media>/after`**: the images land there with their flow names (`01-orders-ios.png`), next to `rn-capture`'s logs (`metro.log`, `maestro.log`, and Maestro's own output under `maestro/`). Only the images are linked from the PR.

   A run takes about a minute, most of it Metro starting and the app settling.

**Failures.** `rn-capture` prints one line saying what went wrong, and exits with a code that says which part failed:

| Exit | Cause | Skip line reason |
| --- | --- | --- |
| 64, 65, 66 | a wrong argument, or a flow without `appId:`, or an app config without a slug | fix the command, and run it again |
| 69 | the simulator isn't booted, or the port is in use | `simulator Screenshots isn't booted`, or try the next port |
| 70 | Metro didn't start (see `metro.log`) | `Metro didn't start: <first error in metro.log>` |
| 71 | the simulator's screen isn't updating | `the simulator's screen isn't updating` |
| 75 | another capture held the simulator for 15 minutes | `simulator busy` |
| anything else | the flow failed (see `maestro.log`) | `step <n> (<step>) not found` |

When the flow fails, read `maestro.log` and the failure screenshot under `maestro/`. Fix the journey, not the app, and run it again, once. If it still fails, the target gets a skip line naming the step; a sign-in screen in the failure screenshot means `not signed in to staging`.

## Worker mode (auto mode)

Several workers run at once, each in its own git worktree. Nothing is shared at test time except the CPU, so keeping workers apart means:

- **its own `node_modules`**, installed in the worktree from the lockfile when the ticket is claimed;
- **its own Jest cache**, in the ticket's state directory, so transformed files (and any inlined environment values) never leak between worktrees;
- **a share of the CPU**: Jest's `--maxWorkers` and Stryker's `--concurrency` are the machine's cores divided by the maximum active workers, capped at 8 and no less than 2.

### Working it out (orchestrator, at preflight)

1. **Package manager and install command** — per "Detect the setup". The orchestrator installs into a worktree without changing directory, so record the form that takes the path: `npm ci --prefix <worktree>`, `yarn install --frozen-lockfile --cwd <worktree>` (Yarn 1), `yarn --cwd <worktree> install --immutable` (Yarn 2+), `pnpm --dir <worktree> install --frozen-lockfile`, or `bun install --frozen-lockfile --cwd <worktree>`.
2. **Node** — `node -v`, run from the main checkout's root, must match the project's `.nvmrc` major version. Workers run in worktrees of the same repo, with the same `.nvmrc`, so they get the same version (see [Node versions](#node-versions)).
3. **Commands** — the test, lint, typecheck and format commands, per "Detect the setup", and the paths each covers.
4. **Job count** — the number of CPU cores (`sysctl -n hw.ncpu` on macOS, `nproc` on Linux) divided by the maximum active workers, capped at 8, no less than 2. Used for both `--maxWorkers` and Stryker's `--concurrency`.
5. **Gitignored files** — list them in the main checkout with `git ls-files --others --ignored --exclude-standard`, skipping `node_modules`, build output (`ios/`, `android/`, `.expo/`, `dist/`, `build/`), caches and editor folders. Leave out `.env` files too: tests mustn't depend on them (see Gotchas). Copy whatever configuration is left — often nothing.
6. **Screenshots** — only when the `ios` target is ready and isn't opted out (see "Screenshots" above). Record the `Screenshots` simulator's UDID, and the env file Metro needs to reach staging: usually the main checkout's `.env`. Workers pass it to `rn-capture` rather than having it copied into their worktrees.

### Preflight checks

Run as part of the orchestrator's preflight (`references/preflight.md`), after the tool check in `quality-gates.md`:

- **Node** — `node -v` from the main checkout's root, and from the scratch worktree below, both match the project's `.nvmrc` major version. ❌ otherwise: the machine isn't switching Node per directory; point the developer at [Node versions](#node-versions).
- **Install** — a frozen install succeeds in a scratch worktree of the epic branch (create it with `git worktree add`, run the install command, run the test suite once from the scratch worktree's root, then remove it — the test run may ask the developer's permission, which is fine at preflight). ❌ with the error if either fails: every claim would fail the same way. Report how long the install and the suite took; that's the per-ticket overhead.
- **Gitignored files** — list the files to copy into each new worktree, per item 5 above. Show the list so the developer can spot anything missing or anything that shouldn't be copied.
- **Screenshots** — the readiness check in "Screenshots" above, unless `ios` is opted out for this repo. If it isn't ready, ⚠️ only, with the setup steps that are missing: "set it up, or opt out". Workers then skip it.

**Smoke test command**, for preflight's headless smoke test: `node -v && npx jest --version`, from the main checkout. If it fails, check whether the worker's sandbox can run Node.

### Project state

What preflight records for this stack in `project.md`:

- the package manager, its install command, and the Node major version;
- the test, lint, typecheck and format commands;
- the job count;
- the files to copy into each worktree;
- screenshots: `ios` ready, not ready (and why), or opted out. When it's ready, also the simulator's UDID and the env file.

### At claim

Once the orchestrator has created a ticket's worktree (or the epic review's):

1. Copy in the files listed in `project.md`.
2. Run the recorded install command for the worktree, alone, from the orchestrator's session (it needs the network, which workers' sandboxes don't allow). If it fails, don't start the worker: report it, and leave the ticket claimed so the next tick retries.
3. If `ios` screenshots are ready:
   - give the worker a **Metro port**: the lowest from 8091 up that no other active worker's `worker.md` records, and record it in this worker's `worker.md` (8090 is left for the developer's own captures);
   - check the simulator is booted, and `xcrun simctl boot <udid>` it if it isn't. If it won't boot, leave the target out of this worker's prompt; the PR's skip line will say why.

   Workers share the one simulator: `rn-capture`'s lock lets one capture run at a time, and the rest wait.

### Worker prompt

The orchestrator puts this block in the worker's prompt, after the list of inputs, filled in from `project.md`:

```markdown
Environment: run every command on the host, from your worktree, with <package manager>. Dependencies are already installed; never install, add or remove packages yourself — a dependency change is a sensitive change for the plan. Node <major> is picked from the worktree's `.nvmrc`; if `node -v` shows another major version, park with `agent:needs-input`.

- Jest: always pass `--cacheDirectory <state dir>/jest-cache --maxWorkers <jobs>`.
- Stryker: pass `--concurrency <jobs>`.
- Commands: test `<test command>`, lint `<lint command>`, typecheck `<typecheck command>`, format `<format command>`.

Never run `expo start`, `expo run`, `expo prebuild`, EAS commands, cache resets, or project recipes that wrap them. Metro runs only inside `rn-capture`.
```

When `ios` screenshots are ready, add:

```markdown
Screenshots: ios, on simulator <udid>, per "Screenshots" in the stack's environment.md. Write the journey to <state dir>/journey.yaml and capture with:

rn-capture <worktree> <port> <udid> <state dir>/journey.yaml <state dir>/media/<before|after> <env file>

Run it by name, as one command with nothing chained to it: only that form is allowed outside the sandbox.
```

Otherwise add `Screenshots: ios skipped: <reason from project.md>`.

### Using it (worker)

- Run each command from the worktree root, with the flags in your prompt.
- If a ticket's approved plan includes a dependency change, park with `agent:needs-input` before making it: the developer adds the package on the branch (`npx expo install <package>` picks the version the SDK expects) and swaps to `agent:answered`.
- Leave `ios/` and `android/` alone: they're generated, and gitignored.

### Cleaning up (orchestrator)

Nothing beyond the orchestrator's own clean-up: `node_modules` and the copied files go with the worktree, and the Jest cache and Stryker files with the ticket's state directory. `rn-capture` stops its own Metro; if a worker was killed mid-capture and something still listens on its Metro port (`lsof -nP -iTCP:<port> -sTCP:LISTEN`), stop that process. A lock left behind is taken over by the next capture, since its owner has exited.
