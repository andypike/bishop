# Screenshots

When a ticket changes the UI, its PR shows **before and after screenshots** of each screen it touched, so a reviewer can compare them without running the branch. The same images go in the ticket's final Linear comment, where clients with guest access see them. This works in interactive and auto mode, for every stack that has a **Screenshots** section.

What's the same for every stack is here. How a stack captures its screens is in that stack's files:

- `stacks/<stack>/stack.md` → **Screenshots** lists the stack's **UI paths** and **targets**.
- `stacks/<stack>/environment.md` → **Screenshots** gives each target's one-off setup, its readiness check, and how to capture.

A stack without these sections has no screenshots, and its tickets go on as before.

**Screenshots are mandatory for UI changes.** A ticket that touches the stack's UI paths captures every target that isn't opted out, unless the plan agreed an exemption for it (see [Exemptions](#exemptions)). A capture that fails for any other reason stops the ticket until it's fixed (see [When a capture fails](#when-a-capture-fails)): a reviewer comparing before and after is the point, and a "before" missed at the start can't be taken once the branch has changed.

## Targets and views

A **target** is something that can capture screens: for Rails, `browser`; for React Native, `ios` and `android`. A target is set up, checked and opted out of as a whole.

Each target captures one or more **views**: the browser captures `desktop` and `mobile`, at the widths in the stack's file, and each simulator or emulator captures one phone. Every captured step produces one image per view.

## Screen width

Phone screens are captured **390 points wide** by default. A build is easiest to compare with its design when both are the same width. The usual width for phone designs changes as new devices come out, so it's a setting for each repo, in `~/.bishop/screenshots.json`:

```json
{ "acme/shop-app": { "width": 402 } }
```

No `width` means 390. A `width` in the file is the developer's decision, even when it's 390 or differs from the designs: follow it, and don't raise the difference again.

**A width that doesn't match never stops a ticket.** It isn't a failed capture, a target that isn't ready, or a question in the plan.

**When the designs are another width.** In Phase 2, when the ticket links to designs, read the width of their frames (`get_metadata` gives it, for Figma). If the repo has no `width` set and the designs differ from the width a view captures:

- **A target that can be any width** (a browser): capture the matching view at the designs' width, and say so in the plan's journey. There's nothing to set up.
- **A target with a fixed width** (a simulator): capture at 390, and list it under the plan's **Assumptions**: the designs' width, the width being captured, the setup steps for a matching device (in the stack's `environment.md`), and that setting the repo's `width`, to either number, settles it for later tickets. In interactive mode, offer to set it up or save the choice now. In auto mode, never change the file or a device.

**When no device has the width.** Capture on the ready device closest to it. Setting up a matching one can happen at any time, alongside the work.

Take a ticket's before and after images at the same width, on the same device, even if a better match is set up in between.

When the images aren't at the designs' width, say so in one line under the PR's table: `Captured at 390 wide; the designs are 375 wide.` A phone-width difference changes how much room flexible parts have and where text wraps. It doesn't explain a wrong colour, font size, icon or order.

## When a ticket gets screenshots

A ticket gets screenshots when its plan touches any of the stack's UI paths. Every target that isn't opted out captures, unless the plan exempts it.

### Exemptions

A target is skipped only for one of these reasons, and only when the plan says so and the developer approved it at the plan gate:

- the diff touches no UI paths (no Screenshots section at all);
- the stack's **When not to capture** list covers the change: for React Native, an app ticket that relies on an endpoint that isn't on staging yet;
- the target is opted out for the repo (see [Opting out](#opting-out));
- `gh` can't attach images on this machine (preflight warns about it), so no PR can carry them until it's upgraded.

Each exempt target gets a skip line in the PR, with the agreed reason (see [Skip lines](#skip-lines)). A target that isn't ready, a device that won't launch the app, an expired sign-in or a capture error is **not** an exemption: it's a failure, handled below.

### When a capture fails

If the before or after capture fails on a target the plan didn't exempt:

- **Auto mode:** park with `agent:needs-input` (trigger 11 in `references/escalation.md`). The comment names the target and the step that failed, the error, and the likely fix — the dev build on the device is older than a native change on the epic (rebuild and reinstall), the app isn't signed in to staging, the device isn't booted, the browser container isn't running. Once the developer has fixed it and swapped to `agent:answered`, retry the capture where it stopped (the before capture before any slice, the after capture before the PR).
- **Interactive mode:** show the developer the same, and wait for them to fix it or to agree an exemption.

Never capture "before" from code that already has the ticket's changes, and never open the PR with a failed capture standing in for an image. The developer can still agree an exemption in their reply ("skip android for this one"): the PR then gets a skip line with their reason.

## The journey, in the plan

A plan that touches UI paths gets a **Screenshots** section. It describes a **journey**: ordered, named steps that start from the app's start screen, with the steps to capture marked. A journey can be replayed, unlike a list of URLs, so later features (a narrated demo video, say) can follow the same path.

```markdown
## Screenshots

Targets: browser (desktop, mobile)
Width: mobile 390
Data: an admin, signed in, with two orders (one exported)

1. `orders` — open Orders from the menu → **capture**
2. `order` — open the first order
3. `export-dialog` — click Export, choose CSV → **capture** (design 12:34)
```

- **Design nodes**, for a ticket with designs: each captured step names the frame it should match. A step with no design says `no design`.
- **Step names** are short, lowercase and hyphenated. They name the images and the PR rows.
- **Data** says what the journey needs to exist. The stack's file says where that data comes from: Rails builds it with factories in the test database; React Native uses what's already on staging. Name the account for each step, per [States and accounts](#states-and-accounts).
- **Width** is the width phone screens are captured at, per [Screen width](#screen-width).
- **Targets** lists every target that isn't opted out. A target exempted for this ticket is listed with its reason (`android: exempt, endpoint not on staging yet`), so the developer agrees it with the rest of the plan. A target that isn't ready yet is listed as `not ready: <reason>`, flagged in the plan's questions: it has to be fixed before Phase 5, or exempted.

The developer approves the journey at the plan gate with the rest of the plan. In auto mode, it's part of the plan-for-approval comment.

## States and accounts

A screen is only checked in the states someone looked at. An account with everything filled in never shows the empty state, and one with no photo never shows the photo header.

**In the plan**, list every state the ticket builds or changes (for a ticket with designs, every state they show), and how each will be captured:

- **data the journey can create**, such as factories in a test database;
- **an account already in that state**, by its name in the list below;
- **steps that create it**, undone at the end.

A state none of these can produce is one of the plan's **Questions**: the developer prepares an account or data for it, or agrees it's checked in code only. Never leave it out quietly, and never treat it as an assumption.

**The list of accounts.** For a stack whose data comes from a server, the repo's entry in `~/.bishop/screenshots.json` can name accounts kept for screenshots, what state each is in, and the device signed in to it:

```json
{
  "acme/shop-app": {
    "width": 390,
    "accounts": {
      "new": { "state": "signed in, onboarding not started", "ios": "<udid>" },
      "complete": { "state": "photo, two orders, one exported", "ios": "<udid>", "android": "emulator-5580" },
      "signed-out": { "state": "no one signed in", "ios": "<udid>" }
    },
    "reset": "how the developer puts them back, in a sentence"
  }
}
```

Never put a password, a sign-in code or a token in it, or in Linear, a PR or a repo. With no list, the plan says what state the signed-in account is in, if that's known, and asks for what it isn't.

**Leave accounts as you found them.** Other tickets use them at the same time. Prefer journeys that stop before saving. When one has to save, undo it in the same journey, and check that it was undone. What can't be undone (finishing onboarding, say) needs the developer's agreement in the plan. If an account is left changed, say so in the PR and the final comment: what changed, and how to put it back.

**Every planned state must have its image.** After each run, compare the images with the plan's list, and look at each one: it shows the state it's named for. A missing or wrong one is a failed capture (see [When a capture fails](#when-a-capture-fails)), even when the run itself reported no error. Don't make a captured step conditional ("if this is visible, capture it"): a state that isn't there is then skipped without anyone knowing. Conditions are for clearing things out of the way, such as a system prompt.

## When they're taken

- **Before**: at the start of Phase 5, after the ticket branch is settled (in auto mode, after the epic merge) and before the first slice. The images show the PR's base. A step whose screen doesn't exist yet, or that needs data or routes the base doesn't have, is recorded as **new**, with no before image.
- **After**: at the end of Phase 6, once the gate is clean, so the images show the final code. If a later fix loops back through Phase 6, take them again.

Both runs walk the same journey. If the after run can't reach a step it reached before, that's a finding to look at: the change may have broken the journey. Either fix it, or treat it as a failed capture.

## The media folder

Images are saved in the ticket's **media folder**:

- auto mode: `<state dir>/media/`;
- interactive mode: `$TMPDIR/<TICKET-ID>/media/`.

The before images go in `media/before/`, and the after images in `media/after/`. Each is named `<nn>-<step>-<view>.png`, where `<nn>` is the step's number: `03-export-dialog-mobile.png`. Never write the images inside the repo, or `git add` could pick them up.

## Opting out

Every target is on unless the developer opts out. Opt-outs are recorded in `~/.bishop/screenshots.json`, per GitHub repo and target:

```json
{ "acme/shop-web": { "browser": "off" } }
```

A missing file, or a repo or target missing from it, means on. The file is per developer, because whether a target works depends on their machine. It also holds the repo's `width` (see [Screen width](#screen-width)) and `accounts` (see [States and accounts](#states-and-accounts)).

**Readiness.** Each target has a readiness check in the stack's `environment.md`.

- **Interactive mode, Phase 2:** run the readiness check for each target that isn't opted out. For each one that isn't ready, ask once:
  - **Set it up now**: show the steps from the stack's file. Setup that changes the project (a gem, a support file) is added only with the developer's approval, as its own commit.
  - **Exempt it for this ticket**, for one of the reasons in [Exemptions](#exemptions).
  - **Opt out for this repo**: write it to the file.
- **Auto mode:** preflight runs the readiness checks and warns about any target that isn't ready, without blocking (see `references/preflight.md`). The orchestrator runs them again at claim. The worker prompt lists each target that isn't opted out, as ready or `not ready: <reason>`. Planning doesn't need a device, so a target that isn't ready doesn't stop the claim, but the plan flags it, and if it's still not ready when the before capture runs, the worker parks.

## Uploading

### The PR

The PR body's `## Screenshots` section is a table, with a row for each captured step and view. It links the local files:

```markdown
## Screenshots

| Step | Before | After |
| --- | --- | --- |
| Orders (desktop) | ![Before: orders, desktop](<media>/before/01-orders-desktop.png) | ![After: orders, desktop](<media>/after/01-orders-desktop.png) |
| Export dialog (desktop) | New | ![After: export-dialog, desktop](<media>/after/03-export-dialog-desktop.png) |

Screenshots skipped (android): no emulator found.
```

`<media>` is the media folder's absolute path. Pass every linked file to `gh pr create` with `--attach <file>`, once per file, by its absolute path. Don't `cd` into the media folder to shorten the paths: a command that doesn't start with `gh` runs sandboxed and can't reach GitHub (see "Pushing" in `references/git.md`). gh uploads each one and swaps its local path in the body for a GitHub URL, which only people with access to the repo can open. One command takes up to 50 files, each up to 10MB.

**If uploading fails partway**, gh still creates the PR, exits with an error, and prints the PR's URL. **Never create the PR again.** Take its number from the URL and finish with:

```bash
gh pr edit <number> --body-file <body file> --attach <file> --attach <file> …
```

If that fails too, replace the table in the body with a skip line (`Screenshots skipped: upload failed`) and carry on.

**With designs**, add a **Design** column before the others, holding each step's design:

```markdown
| Step | Design | Before | After |
| --- | --- | --- | --- |
| Export dialog (desktop) | ![Design: export-dialog](<media>/design/03-export-dialog.png) | New | ![After: export-dialog, desktop](<media>/after/03-export-dialog-desktop.png) |
```

Save each design image as `media/design/<nn>-<step>.png`: export its frame with `download_assets` at scale 2, then download it as in "Fetching from Figma" in `references/design.md`. A design supplied as an image is copied there. Attach each file once, even when several rows link it. A step with no design has `—`.

### Linear

The final comment on the ticket (Phase 8) carries the same table, with the images uploaded to Linear rather than linked from GitHub. GitHub's image links only work for people with access to the repo, and clients reading Linear may not have that.

Upload each image through the Linear MCP, **one file at a time**, because each signed URL expires after 60 seconds:

1. `prepare_file_upload` with the file's name, content type (`image/png`) and exact size in bytes.
2. Upload the file to the returned URL, sending every returned header exactly as given. A missing or altered header gets a 403. Run it in this form, alone:

   ```bash
   curl -X PUT --data-binary @<absolute path to the file> -H "<header>: <value>" … -sS -o /dev/null -w "%{http_code}" "<upload URL>"
   ```

   The command must start with `curl -X PUT --data-binary @`, because that's the form auto mode's settings allow. Use the file's absolute path, and put nothing before the command (no `cd … &&`) or after it (no pipes). A `200` means it worked.
3. Use the returned markdown in the comment.

Upload the next file only once the previous one has finished. Uploads are private to the workspace and its guests. If an upload fails, the comment gets a skip line for it, and the PR keeps its images.

## Skip lines

An exempt target, or an upload that failed after the images were captured, is reported as one line, in the PR and in the final comment:

```
Screenshots skipped (<target>): <reason>
```

Use one line per target, with the reason agreed in the plan or given by the developer: `opted out`, `endpoint not on staging yet`, `upload failed`. Leave out `(<target>)` when the reason applies to every target. A ticket whose diff touches no UI paths needs no line at all. A failed capture never becomes a skip line on its own: it parks the ticket (see [When a capture fails](#when-a-capture-fails)).
