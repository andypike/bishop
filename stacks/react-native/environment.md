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

How the `ios` and `android` targets capture a journey, per [`references/screenshots.md`](../../references/screenshots.md). The journey is a [Maestro](https://maestro.dev) flow, written for the ticket and never committed; one flow serves both targets. It drives the project's **development build** on a simulator or emulator kept for screenshots, signed in to staging, with the JavaScript served by a Metro started from the checkout being captured.

`rn-capture`, in this plugin's `bin/`, does the running. It's on the Bash tool's `PATH` while the plugin is enabled, so run it by name; workers' settings allow it, outside the sandbox, only by that name. For one journey on one device, it:

1. takes the device's lock, so captures on it never overlap (it waits up to 15 minutes for another one);
2. checks the device is booted, with a development build of the app on it. A device that exists but is shut down, it boots headless first: the screenshot simulator by its UDID, or the `Screenshots` AVD on the serial's port (`emulator-5580` → port 5580). It waits up to 3 minutes for that;
3. starts Metro from the checkout, on the port it's given (on Android, forwarded to the emulator with `adb reverse`);
4. fixes the status bar at 9:41 with a full battery, and checks the device's screen is updating: it changes the clock and checks the screenshot changes with it. A busy machine can be slow to redraw, so it tries four times, waiting longer each time, before it fails;
5. opens the development build on that Metro, and waits until the screen stops changing;
6. runs the flow, and copies its screenshots into the output folder;
7. then, whatever happened, stops Metro, puts the status bar back and releases the lock.

The examples use a fictitious app, `com.example.shop`, and ticket ENG-123.

### Setup

Each target needs its own device; Maestro and the switch are shared. Only the switch (part 4) changes the project, so the developer adds it, or approves the agent adding it as its own commit. The rest changes only the developer's machine.

**1. Maestro**, which needs Java 17 or newer:

```bash
brew install openjdk@17
brew tap mobile-dev-inc/tap
brew install mobile-dev-inc/tap/maestro
maestro --version
```

**2. `ios`: a simulator for screenshots**, named `Screenshots <width>`, kept apart from the one the developer works in. A capture reopens the app on its own Metro and leaves it disconnected when it stops, which would interrupt the developer's own session. Pick a device with the repo's screen width, 390 by default (see "Screen width" in [`references/screenshots.md`](../../references/screenshots.md)):

| Width | Devices |
| --- | --- |
| 375 | iPhone 11 Pro, iPhone SE (3rd generation) (a shorter screen) |
| 390 | iPhone 16e, iPhone 14 |
| 393 | iPhone 16, iPhone 15 |
| 402 | iPhone 17, iPhone 17 Pro, iPhone 16 Pro |
| 420 | iPhone Air |
| 430 | iPhone 16 Plus |
| 440 | iPhone 17 Pro Max |

```bash
xcrun simctl create "Screenshots 390" "iPhone 16e"   # prints the new simulator's UDID
xcrun simctl boot <udid>
```

`xcrun simctl list devicetypes` lists what's installed. For a device that isn't in the table, divide `mainScreenWidth` by `mainScreenScale`:

```bash
plutil -p "/Library/Developer/CoreSimulator/Profiles/DeviceTypes/iPhone 16e.simdevicetype/Contents/Resources/profile.plist" | grep mainScreen
```

Set up one simulator for each width the developer's projects use; they can all stay installed. One named just `Screenshots`, from before widths were named, still works: its width is its device's.

Run it **headless**: booted with `simctl`, without the Simulator app. A Simulator window that's open but hidden behind other windows can stop drawing, and its screenshots then show an old frame; `rn-capture` checks for this and fails. If the Simulator app has to be open, keep the window visible. Quitting the Simulator app shuts down its simulators; the next capture boots this one again, headless.

Install the development build. Copy it from a simulator that already has it, or install it the way the developer usually does (Expo Orbit, or a simulator build from EAS):

```bash
xcrun simctl install <udid> "$(xcrun simctl get_app_container <other udid> com.example.shop app)"
```

Sign in to staging, which needs the simulator on screen once: `open -a Simulator --args -CurrentDeviceUDID <udid>`. Start Metro from the checkout the usual way, open the app, sign in, then stop Metro, quit the Simulator app, and boot the simulator headless again. The sign-in stays in the app's data.

**One simulator per account.** When the app needs signing in, switching accounts usually takes a code or password a worker doesn't have. So keep a simulator for each account the project needs (see "States and accounts" in [`references/screenshots.md`](../../references/screenshots.md)), named `Screenshots <width> <account>`, such as `Screenshots 390 new`. Install the development build on each, sign each in once, and list them in `~/.bishop/screenshots.json`. Keep one signed out for the sign-in screens. `rn-native-deps` updates them all, and installing over an app keeps its sign-in. One Android emulator is usually enough, signed in to the fullest account, since exact comparison happens on iOS.

**3. `android`: an emulator for screenshots**, an AVD named `Screenshots`, kept apart from the developer's for the same reason. The screen width setting doesn't apply to it: sizes are compared with the design on iOS. Any current phone and system image will do: `avdmanager list device` and `sdkmanager --list_installed` show what's there.

```bash
avdmanager create avd -n Screenshots -d pixel_8 -k "system-images;android-36;google_apis_playstore;arm64-v8a"
nohup emulator -avd Screenshots -port 5580 -no-window -no-audio -no-boot-anim -dns-server 8.8.8.8,1.1.1.1 > /dev/null 2>&1 &
```

`avdmanager` is in `$ANDROID_HOME/cmdline-tools/latest/bin`, and `emulator` in `$ANDROID_HOME/emulator`. The fixed `-port 5580` gives it a fixed adb serial, `emulator-5580`, which is how `rn-capture` and the readiness check find it. It runs headless here too; it can also run in a window.

Always start it with `-dns-server`. Without it, an emulator left running for days can stop finding any hostname while still reaching IP addresses: the app then stays on its loading spinner. To check, run `adb -s emulator-5580 shell ping -c 1 <the API's hostname>`; `unknown host` means it needs restarting. The public servers can't find a hostname that exists only on a private network or VPN, so use that network's own DNS server for those.

Install a **development build**: one built with `developmentClient: true`, usually the `development` profile in `eas.json`. A build from any other profile, even one with internal distribution, is a release build that runs only its own bundle, and `rn-capture` refuses it. Install the APK with Expo Orbit or `adb -s emulator-5580 install <apk>`. If a release build of the app is already there, `adb install` fails on the signature: `adb -s emulator-5580 uninstall com.example.shop` first.

Sign in to staging, which needs the emulator on screen once: stop the headless one (`adb -s emulator-5580 emu kill`), start it with a window (`emulator -avd Screenshots -port 5580 -dns-server 8.8.8.8,1.1.1.1`), start Metro the usual way, open the app, sign in, then close it and start it headless again.

After a new build, install it on every screenshot device: a capture can't run native changes. For a ticket that adds native packages, `rn-native-deps` does the builds and the installs (see "Native dependencies" below).

**4. A switch in the app's entry file** (usually `App.tsx`), off unless a capture turns it on. It hides the development build's warning toasts and its floating tools button, which would otherwise appear in screenshots:

```ts
import { LogBox } from "react-native"

// Screenshots for pull requests: nothing from the development build over the app.
if (__DEV__ && process.env.EXPO_PUBLIC_SCREENSHOTS) {
  LogBox.ignoreAllLogs()
  require("expo-dev-client").setToolsButtonVisible(false)
}
```

`rn-capture` sets `EXPO_PUBLIC_SCREENSHOTS=1` for its Metro only; the developer's own Metro never does, and `__DEV__` keeps it out of release builds.

`rn-capture` also hides the tools button natively, through the dev client's own launch switches (`__expo_disable_fab`, `__expo_disable_onboarding`, `__expo_disable_auto_launch`) on its deep link, so the button stays hidden even if the switch doesn't run. The warning toasts have no such switch.

If the project's `babel.config.js` inlines environment variables at transform time (`transform-inline-environment-variables`), Metro's transform cache, keyed on file content, can serve `App.tsx` with `EXPO_PUBLIC_SCREENSHOTS` baked in as undefined, and the switch never runs. Give screenshot runs their own cache in `metro.config.js`:

```js
if (process.env.EXPO_PUBLIC_SCREENSHOTS) {
  config.cacheVersion = `${config.cacheVersion ?? ""}screenshots`
}
```

### Readiness check

Both targets need:

1. `maestro --version` prints a version.
2. The app's entry file has the `EXPO_PUBLIC_SCREENSHOTS` switch.

The app's IDs are in `npx expo config --type public --json`: `ios.bundleIdentifier` and `android.package`.

**`ios`** is ready when:

1. A simulator for screenshots exists and is booted. `xcrun simctl list devices` shows it as `Screenshots <width> (<udid>) (Booted)`, or just `Screenshots`. Prefer the one with the repo's screen width, and use the closest ready one when there isn't one.
2. The development build is installed on it: `xcrun simctl get_app_container <udid> com.example.shop` prints a path.

**`android`** is ready when:

1. `emulator -list-avds` lists `Screenshots`, and it's running: `adb devices` lists `emulator-5580` as `device`, and `adb -s emulator-5580 emu avd name` prints `Screenshots`.
2. A development build is installed on it: `adb -s emulator-5580 shell dumpsys package com.example.shop | grep -c devlauncher` prints more than 0.

When a device exists but isn't running, starting it (`xcrun simctl boot <udid>`, or the headless `emulator` command above) is part of setting up, not a project change. `rn-capture` starts it too, so a device that's shut down when a capture runs doesn't stop the capture.

Whether the app is signed in to staging can't be checked in advance. A journey that lands on a sign-in screen fails at its first step: a failed capture, whose parking comment says `not signed in to staging`.

### Capture

1. **Write the journey** as a Maestro flow in the ticket's folder, never in the repo: `$TMPDIR/<TICKET-ID>/journey.yaml` in interactive mode, `<state dir>/journey.yaml` in auto mode. Both targets run the same file.

   ```yaml
   # One-off screenshots for ENG-123. Not committed.
   appId: ${APP_ID}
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
   - takeScreenshot: 01-orders-${VIEW}
   - tapOn: "Order #1001.*"
   - tapOn: "Export"
   - extendedWaitUntil:
       visible: "Choose a format"
       timeout: 20000
   - waitForAnimationToEnd:
       timeout: 10000
   - takeScreenshot: 03-export-sheet-${VIEW}
   ```

   - **`${APP_ID}` and `${VIEW}`**: `rn-capture` passes the app's ID on the device's platform, and the view, `ios` or `android`. Write `appId: ${APP_ID}` and end every screenshot name with `-${VIEW}`.
   - **Don't launch or stop the app.** `rn-capture` has opened it, and waited for it to settle, before the flow starts.
   - **Go to a known screen first.** An app can reopen on the screen it was last on, or on whichever tab it starts with, so the first step taps the tab or menu item the journey starts from.
   - **Wait for each screen before capturing it**: `extendedWaitUntil` something only that screen shows, then wait for any loading indicator to go, then `waitForAnimationToEnd`. Maestro reads the screen's accessibility labels, not its pixels, so a label can be there before it's drawn.
   - **Match the way Maestro does.** A text selector is a regular expression that must match a whole label: `"Order #1001.*"`, not `"Order #1001"`, when the label goes on. Prefer the project's `testID`s (`id:`) where it has them. To see the labels on screen, run `maestro --udid <device> hierarchy` while the app is open. Labels can differ between platforms; where they do, match both (`"Export|EXPORT"`), or use a `testID`.
   - **Close what the journey opens**, such as a sheet or a dialog, before going on, unless the next step is inside it.
   - **Never put `takeScreenshot` inside a `runFlow` with a `when` condition.** If the condition isn't met, Maestro skips it and still passes. Assert the state first (`extendedWaitUntil` something only that state shows), so the flow fails when it isn't there.
   - **One flow per account.** When the journey uses several accounts, write `journey-<account>.yaml` for each, and run each on that account's device, into its own folder: each run clears the earlier images for its view. Then copy the images into `<media>/before` or `<media>/after`.
   - **Name each screenshot** `<nn>-<step>-${VIEW}`, as `rn-capture` keeps Maestro's names.
   - **The before run** uses the same flow, minus the steps the base code can't reach (a new screen, or a button the ticket adds). Those steps are recorded as new.

2. **Run it** once per ready target, one after the other, outside the sandbox, from anywhere:

   ```bash
   rn-capture <checkout> <port> <device> $TMPDIR/ENG-123/journey.yaml <media>/before [<env file>]
   ```

   - **`<checkout>`**: the repo checkout at the code to capture. Metro serves whatever is checked out there, and reads its `.env`, so the app talks to staging.
   - **`<port>`**: in interactive mode, 8090, or the next free port, since the developer's own Metro usually has 8081. A worker uses the port in its prompt.
   - **`<device>`**: the screenshot simulator's UDID (the one signed in to the account the flow needs) for `ios`, or `emulator-5580` for `android`. A UDID means iOS; anything else is an adb serial.
   - **`<env file>`**, only when the checkout has no `.env` of its own (a worker's worktree): `rn-capture` copies it in as `.env` for Metro, and deletes it when the capture ends.
   - **`<media>/before`** or **`<media>/after`**: the images land there with their flow names (`01-orders-ios.png`, `01-orders-android.png`), next to `rn-capture`'s logs (`metro.log`, `maestro.log`, and Maestro's own output under `maestro/`, one folder per run). Each run first deletes the images for its own view, so a capture repeated into the same folder leaves only that run's images for that view; the other view's are kept. Only the images are linked from the PR.

   A run takes under a minute, most of it Metro starting and the app settling.

**Failures.** `rn-capture` prints one line saying what went wrong, and exits with a code that says which part failed:

| Exit | Cause | Reason to report |
| --- | --- | --- |
| 64, 66 | a wrong argument, or a missing file | fix the command, and run it again |
| 65 | the Expo config couldn't be read, or has no ID for this platform | `couldn't read the Expo config` |
| 69 | the device isn't booted and couldn't be started (it doesn't exist, or didn't boot within 3 minutes), the app on it isn't a development build, or the port is in use | `simulator Screenshots couldn't be started`, `emulator Screenshots has no development build`; for the port, try the next one |
| 70 | Metro didn't start (see `metro.log`) | `Metro didn't start: <first error in metro.log>` |
| 71 | the device's screen isn't updating: the clock didn't change in four tries. The two frames of the last try are kept as `screen-check-1.png` and `screen-check-2.png` in the output folder; look at them before reporting | `the simulator's screen isn't updating` |
| 75 | another capture held the device for 15 minutes | `simulator busy` or `emulator busy` |
| anything else | the flow failed (see `maestro.log`) | `step <n> (<step>) not found` |

When the flow fails, read `maestro.log` and the failure screenshot in the run's folder under `maestro/` (the failure line names it). Fix the journey, not the app, and run it again, once. If it still fails, the capture has failed: stop, per "When a capture fails" in `references/screenshots.md`, naming the step. A sign-in screen in the failure screenshot means `not signed in to staging`; an error screen at launch after a native change on the epic usually means the dev build on the device is out of date: `rn-native-deps <TICKET-ID>`, with no packages, rebuilds and reinstalls it.

## Native dependencies

A package with native code needs a new development build on the screenshot devices before a capture can show it: the build already on them can't load the new native modules. `rn-native-deps`, in this plugin's `bin/`, does the whole round for one ticket. The developer runs it, never a worker:

```bash
rn-native-deps ENG-123 react-native-pager-view expo-clipboard   # auto mode: the ticket's worktree
rn-native-deps ~/code/acme/shop-app expo-clipboard              # interactive: a checkout on the ticket branch
```

1. **Finds the checkout.** A ticket ID means the auto mode worktree, `~/.bishop/projects/<project>/worktrees/<TICKET-ID>`; it refuses while that ticket's worker is running. A path is used as it is, and its branch name gives the ticket ID. Either way it refuses a checkout with uncommitted changes.
2. **Chooses the EAS profiles**, before it installs anything, so a problem with `eas.json` stops it before the commit. For Android it uses the profile with `developmentClient: true`; for iOS, the one that also has `ios.simulator: true`. When several iOS simulator profiles fit, it takes the one whose `env` matches the Android profile's, once `extends` is resolved, so both builds use the same backend. If it still can't choose, it stops and lists the candidates: name the profile with `--ios-profile <name>` or `--android-profile <name>`.
3. **Installs and commits:** `npx expo install <packages>`, which picks the versions the SDK expects, shows the diff, and commits it all as `<TICKET-ID>: Add <packages>`. It doesn't push: the worker pushes with its own commits.
4. **Stops there when nothing native changed.** It compares the project's native fingerprint (`@expo/fingerprint`, which `expo` ships) before and after the install. A JavaScript-only package leaves it unchanged, and the builds on the devices still work.
5. **Builds both platforms on EAS** with those profiles, in parallel, and waits: usually 10–25 minutes. EAS builds, not local ones, because they're all signed with the same key, so installing one over another keeps the app's data and its staging sign-in.
6. **Installs each build on its screenshot device**, holding the device's lock (the same one `rn-capture` takes), so it never swaps the app mid-capture. Every simulator named `Screenshots`, `Screenshots <width>` or `Screenshots <width> <account>` gets the iOS build, so none is left on an old one. It boots each simulator, or starts the `Screenshots` emulator headless, if it isn't running. If the Android install fails on the signature, because the app there came from a local build, it uninstalls the app and installs again, then prints how to sign in to staging once more.
7. **Checks each device** with the readiness check above, then prints a comment to paste into the ticket.

If one platform's build fails, it still installs the other, says which failed, and exits 1. Run it again for that platform with no packages: `rn-native-deps --platform ios ENG-123` builds and installs without installing anything. The same form rebuilds after any other native change, such as the Expo config or its plugins. Its logs and downloads are in `<ticket state dir>/native-deps/` in auto mode, and in `$TMPDIR/<TICKET-ID>/native-deps/` otherwise.

It needs `eas login` once, and the screenshot devices set up as in "Setup" above.

**Interactive mode:** when the plan adds a native package, offer to run `rn-native-deps <checkout> <packages>` for the developer, outside the sandbox, in the background. The before screenshots are taken first, on the build already on the devices.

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
6. **Screenshots** — only when the `ios` or `android` target is ready and isn't opted out (see "Screenshots" above). Record each ready target's device (the screenshot simulator's UDID and its width, `emulator-5580`), and the env file Metro needs to reach staging: usually the main checkout's `.env`. Workers pass it to `rn-capture` rather than having it copied into their worktrees.

### Preflight checks

Run as part of the orchestrator's preflight (`references/preflight.md`), after the tool check in `quality-gates.md`:

- **Node** — `node -v` from the main checkout's root, and from the scratch worktree below, both match the project's `.nvmrc` major version. ❌ otherwise: the machine isn't switching Node per directory; point the developer at [Node versions](#node-versions).
- **Install** — a frozen install succeeds in a scratch worktree of the epic branch (create it with `git worktree add`, run the install command, run the test suite once from the scratch worktree's root, then remove it — the test run may ask the developer's permission, which is fine at preflight). ❌ with the error if either fails: every claim would fail the same way. Report how long the install and the suite took; that's the per-ticket overhead.
- **Gitignored files** — list the files to copy into each new worktree, per item 5 above. Show the list so the developer can spot anything missing or anything that shouldn't be copied.
- **Screenshots** — the readiness check in "Screenshots" above, for each of `ios` and `android` that isn't opted out for this repo. A target that isn't ready is ⚠️ only, with the setup steps that are missing: "set it up, or opt out". Workers then flag it in the plan, and park if it still isn't ready when they capture.

**Smoke test command**, for preflight's headless smoke test: `node -v && npx jest --version`, from the main checkout. If it fails, check whether the worker's sandbox can run Node.

### Project state

What preflight records for this stack in `project.md`:

- the package manager, its install command, and the Node major version;
- the test, lint, typecheck and format commands;
- the job count;
- the files to copy into each worktree;
- screenshots: `ios` and `android` each ready, not ready (and why), or opted out; each ready target's device; and the env file.

### At claim

Once the orchestrator has created a ticket's worktree (or the epic review's):

1. Copy in the files listed in `project.md`.
2. Run the recorded install command for the worktree, alone, from the orchestrator's session (it needs the network, which workers' sandboxes don't allow). If it fails, don't start the worker: report it, and leave the ticket claimed so the next tick retries.
3. If any screenshot target is ready:
   - give the worker a **Metro port**: the lowest from 8091 up that no other active worker's `worker.md` records, and record it in this worker's `worker.md` (8090 is left for the developer's own captures). One port serves both targets, since the worker captures them one after the other;
   - check each ready target's device is running, and start it if it isn't (`xcrun simctl boot <udid>`; the headless `emulator` command in "Setup"). If one won't start, list that target as `not ready: <why>` in this worker's prompt.

   Workers share each device: `rn-capture`'s lock lets one capture run on it at a time, and the rest wait.

### Worker prompt

The orchestrator puts this block in the worker's prompt, after the list of inputs, filled in from `project.md`:

```markdown
Environment: run every command on the host, from your worktree, with <package manager>. Dependencies are already installed; never install, add or remove packages yourself — a dependency change is a sensitive change for the plan. Node <major> is picked from the worktree's `.nvmrc`; if `node -v` shows another major version, park with `agent:needs-input`.

- Jest: always pass `--cacheDirectory <state dir>/jest-cache --maxWorkers <jobs>`.
- Stryker: pass `--concurrency <jobs>`.
- Commands: test `<test command>`, lint `<lint command>`, typecheck `<typecheck command>`, format `<format command>`.

Never run `expo start`, `expo run`, `expo prebuild`, EAS commands, cache resets, or project recipes that wrap them. Metro runs only inside `rn-capture`.
```

When mutation testing is off for the ticket (see "Mutation testing" in the orchestrate skill), leave out the Stryker line.

When a screenshot target is ready, add:

```markdown
Screenshots: <ios, on simulator <udid>, <width> wide><, ><android, on emulator-5580>, per "Screenshots" in the stack's environment.md. Write the journey to <state dir>/journey.yaml and capture it on each device, one after the other, with:

rn-capture <worktree> <port> <device> <state dir>/journey.yaml <state dir>/media/<before|after> <env file>

Run it by name, as one command with nothing chained to it: only that form is allowed outside the sandbox.
```

For each target that isn't ready, add `Screenshots: <target> not ready: <reason from project.md>. Flag it in the plan; screenshots are mandatory for UI changes.` For each opted-out target, add `Screenshots: <target> opted out.`

### Using it (worker)

- Run each command from the worktree root, with the flags in your prompt.
- If a ticket's approved plan includes a dependency change, park with `agent:needs-input` before making it, once the before screenshots are taken. The developer adds the packages on the branch and swaps to `agent:answered`. In the parking comment, give the exact command that does it, with the packages the plan names: `rn-native-deps <TICKET-ID> <package>...` (see "Native dependencies" above). It commits them and, when they're native, puts a new development build on the screenshot devices, so the after capture can run. After resuming, check the commit is on the branch before going on.
- Leave `ios/` and `android/` alone: they're generated, and gitignored.

### Cleaning up (orchestrator)

Nothing beyond the orchestrator's own clean-up: `node_modules` and the copied files go with the worktree, and the Jest cache and Stryker files with the ticket's state directory. `rn-capture` stops its own Metro; if a worker was killed mid-capture and something still listens on its Metro port (`lsof -nP -iTCP:<port> -sTCP:LISTEN`), stop that process. A lock left behind is taken over by the next capture, since its owner has exited.
