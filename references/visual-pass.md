# Visual Pass

The part of the epic review that looks at the finished screens. Each ticket's design check compared its own screens, in its own branch. The visual pass looks at all of them together, on the merged epic: screens a later ticket changed, shared components used in places their own ticket didn't cover, and states no ticket captured. It also finds components that were built more than once.

It only looks. Its findings join the code review's in `findings.md`, and the developer decides what's fixed (see `references/epic-review.md`).

## When it runs

Decide for each repo in the review, before starting anything:

| The repo's epic | Visual pass |
| --- | --- |
| Changes the stack's UI paths, and the project has designs | Both parts: the screens and the duplicate search |
| Changes the stack's UI paths, in a project with no designs (`Designs: none`) | The duplicate search only. Nothing is captured |
| Changes no UI paths | Skipped |

Whether the project has designs is the `Designs:` line in its feature document (or BAU document). With no line, or no such document, ask the developer where they are, or whether there are none, and record the answer there.

Say in the review's report what was skipped and why, in one line.

**A target that isn't ready**: check each of the stack's screenshot targets before starting, per its readiness check. If one isn't, ask the developer whether to set it up now or check the screens from the code alone. Never go ahead without images unasked.

**How much to cover.** A large epic has many screens, and each group of them is a design check of its own. As a guide, 18 states of one screen took about 20 minutes and cost about $15. Before starting, tell the developer how many tickets changed UI, and ask whether to cover everything or only some screens or tickets first. Whatever is left out is listed in the report as not covered, never implied to match.

## Starting it

A headless agent does the work, one per repo, started like a fixer. `<visual state dir>` is `epic-review-<n>-<repo>-visual/`, and `<review folder>` is `epic-review-<n>/`.

1. Do the stack's setup for the review worktree, per "At claim" in the stack's `environment.md`, using `review` as the ticket ID. The fixer uses the same setup later, so it's done once.
2. Write `<visual state dir>/prompt.md`:

   ```markdown
   Run the visual pass on the epic branch <epic branch>, following the "Doing the pass" section of <plugin root>/references/visual-pass.md.

   - worktree: <review worktree> (your current directory). Read it; never change or commit anything in it.
   - state directory: <visual state dir>
   - parts: <screens and duplicates | duplicates only>
   - cover: <everything | only these screens or tickets: …>
   - stack: <stack ID> — use the files in <plugin root>/stacks/<stack ID>/.
   - repo: <owner/repo>
   - base: <merge-base SHA>
   - designs: <where the project's designs are | none>
   - Linear project: "<project>". Feature document: <URL>. Architecture document: <URL | none>.
   - tickets: <every ticket merged into this epic>

   <the stack's block, per "Worker prompt" in the stack's environment.md, filled in with `review` as the ticket, then the screenshot width and account lines as in a ticket's prompt>

   Run until visual.md is written, then exit.
   ```

3. Start it with `<plugin root>/bin/start-worker <review worktree> <visual state dir> <plugin root>`, append `Review · visual pass · <repo> · running` to the review's `progress.md`, and wait with `<plugin root>/bin/wait-for-worker <visual state dir>` in the background. It counts as a running fixer does, towards `max_workers`. The code review can run at the same time, since neither changes the code.
4. If it crashes or hits a usage limit, resume it once, as for a fixer. It carries on from `inventory.md` and the reports it has saved. After a second failure, tell the developer what was and wasn't covered, and carry on with the findings there are.

## Doing the pass

**For the headless agent.** Nobody is in the session. Never post to Linear, change code, commit, push or open a PR. Log progress to `<state dir>/progress.md` the way the ticket-workflow skill's "Progress log" section describes.

### 1. List every screen and state

Write `<state dir>/inventory.md`, a table with one row for each state of each screen:

| Screen | State | Design node | Account or data | Image | Result |
| --- | --- | --- | --- | --- | --- |

Build it from all of these, since each misses things the others have:

- **the tickets**: their Design sections, the states in their approved plans, and what their final comments list as outside the ticket or not checked;
- **the diff** from the base: every screen it adds or changes, and every screen that uses a shared component, token or theme value it changes. Those screens may belong to no ticket;
- **the designs**: look through the pages or frames the tickets link to for screens and states nobody listed.

Also write down every difference a person has already **accepted**, from the tickets' comments, their PRs, and the feature document's decisions. Give them to the checker, so they aren't raised again. One the epic has since changed is worth raising.

### 2. Capture them

Capture every row at the repo's width, per `references/screenshots.md` and the stack's `environment.md`, into `<state dir>/media/after/`. Its rules on accounts and states apply: one journey per account, leave accounts as you found them, no conditional captures, and look at each image to check it shows the state it's named for.

A state you can't capture stays in the table as `not captured`, with what's needed (an account in that state, an endpoint on staging). It becomes a finding. Never leave a row out.

An account may not match its description in the list. When it doesn't, say so at the top of the report, with what's different.

### 3. Check shared components first, then each screen

Invoke the `design-checker` agent, per "The design check" in `references/design.md`, with the epic's base, the rows and images it covers, and the accepted differences. There's no plan or single ticket, so give it the inventory's rows as the list of states, and say that everything on those screens is in scope, whichever ticket built it.

1. **Shared components**: one run for the design components the epic builds or changes (the architecture document's Component map, when it has one), each compared with its own design node.
2. **Screens**: one run for each group of related screens, with all their states, usually three to six images. Give it the shared component differences already found, so it doesn't repeat them.

Save each report to `<state dir>/reports/<nn>-<name>.md` as it finishes, and fill in the rows' Result. A `couldn't check` isn't a match: run it once more, then list those rows as not checked.

Run the checks one or two at a time. Don't act on their differences: check each against the design and the code, and drop any the checker misread, with a line saying why.

### 4. Search for duplicates

Look for UI built more than once, in the epic's code and between it and what the app already had:

- components with similar names, props, structure or style values;
- markup and styles repeated inside screens that an existing component already covers;
- two code components for one design component, from the Component map or the design's own component names;
- the same value written as a number in several places where the theme has a token.

Compare the ones you find side by side before reporting them: what's the same, what differs, and where each is used. Then say which it is:

- **The same thing twice** — recommend which to keep, what it needs to cover both, and which call sites change.
- **Significantly different UI or behaviour** — they're right to be separate. List them under "Looked at and left", with the reason. If they share a frame or a row, recommend pulling out only that.

A copy that the architecture document says is deliberate isn't a finding.

### 5. Write the report

Write `<state dir>/visual.md`:

- **Coverage**: `<n> of <n> states captured and checked`, then each one that wasn't and why, and the screens outside what you were asked to cover.
- **Findings**, numbered from 1, shared components first: where (every screen it shows on), design node, the design's value, the build's value, file and line, image, and its kind:
  - **Clear** — the design is unambiguous and the build is wrong;
  - **Decide** — a person has to choose, including each state not captured. Give the choice and a recommendation;
  - **Duplicate** — the components, where each is used, and the recommendation.
- **Looked at and left**: near copies that should stay separate, and why.
- **Matches**: the screens and components with no differences, in one line each.

One cause is one finding, however many screens show it.
