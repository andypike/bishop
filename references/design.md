# Design

How a ticket follows its designs, and how the result is checked against them. It applies to every stack. The stack's `stack.md` has a **Design** section saying where visual values live in its code.

The aim is a build that matches the design because the values were read from it, with a check at the end by an agent that didn't write the code.

## When it applies

| The ticket has | What happens |
| --- | --- |
| Figma designs | Everything below, with exact values |
| A coded prototype (HTML, a repo, a live page) | The same, reading values from its styles |
| Images or PDFs only | Assets, content, order and appearance are followed and checked. Exact sizes can't be read from a picture, so say so, and don't present an estimate as the design's value |
| No UI changes (nothing in the stack's UI paths, or nothing a user would see) | Skipped |
| UI changes but no design, in a project with designs | Ask at the plan stage: the developer gives links, or replies "no design" |
| UI changes, in a project without designs | Skipped, without asking |

**Whether the project has designs** is the `Designs:` line in its feature document (or BAU document): `Designs: none`, or where they are. In auto mode it's in your prompt. With no line, or no such document, treat the project as having designs, and ask when a ticket has none.

**A design that won't open** (no access, a deleted node, no Figma connector) is a question in the plan. Never plan from the ticket's description of it instead.

When the check is skipped, the final comment and the PR say so in one line: `Design check: skipped (<no UI changes | no design | project has no designs>)`.

## Reading the design, in Phase 2

Do this before drafting the plan. A screenshot of a design shows what's there; it doesn't give sizes, colours or font weights, and judging them by eye is how builds drift.

1. **Find every screen and state** the ticket covers, and note each one's node.
2. **Read exact values** for each: `create_session`, then `get_figma_skill` (`figma-design-to-code`), then `get_design_context` on each component and screen. Read the component itself as well as the screen it sits on, and its description, which often says how it should behave. Use `get_screenshot` to see the whole, and `get_motion_context` and `get_interaction_context` for what moves and what opens what.
3. **Match each component** to one in the codebase. Open the code and compare its values with the design's: a component with the right name can still be wrong. Use it, or change it where it's wrong, rather than building another like it. The architecture document's **Component map** says which to use, when it has one; "Shared components" in `references/architecture.md` says when a separate one is right.
4. **Find the assets**, as in [Assets](#assets).
5. **Work out how each state will be captured**, per "States and accounts" in `references/screenshots.md`.
6. **Compare the ticket with the design.** Where they disagree (an order, a label, a missing element, a menu one has and the other doesn't), it's a question.

## In the plan

A plan for a ticket with designs has a **Design** section:

```markdown
**Design**

| Part | Design node | Component | Values |
| --- | --- | --- | --- |
| Add sheet | 12:34 | `BottomSheet` (existing; its background changes) | bg `bgBase`; radius 40; title semibold 14/20 `fgPrimary`; handle 32×3 `fgDisabled`; padding 16 |
| Sheet row | 12:56 | `SheetRow` (new) | height 62; gap 20; icon 18; border `borderSubtle` |

| State | Design node | How it's captured |
| --- | --- | --- |
| Sheet open | 12:30 | `complete` account; tap "+" |
| Sheet with an error | 12:40 | can't be produced on staging: question 2 |

Order and defaults: qualification, role, programme; nothing selected
Motion: none
Assets: `briefcase` icon, from node 12:60, new
Differences: none
```

- **Component** says whether each one exists, changes or is new. A new component that resembles an existing one needs its reason here: what's significantly different.
- **States** has every state the design shows for this ticket, not only the ones that are easy to reach. One that can't be captured is a question.
- **Values** names the theme token for each value, with the number where there's no token. A design value with no matching token is worth a question: it may be a new token or a slip in the design.
- **Differences** lists anything the build would leave out, add, swap or do differently. Each one is also in **Questions**. **A difference from the design is never an assumption**, however small or sensible: the person who'd object is the designer, and they don't read assumptions.
- In the screenshots journey, each captured step names its design node, so the images can be paired.

Save the same section to `<folder>/design-spec.md` (`<folder>` is the state directory in auto mode, `$TMPDIR/<TICKET-ID>` in interactive mode), and build from it in Phase 5.

## Assets

An **asset** is anything in the design that's a file rather than a style: photos, illustrations, background artwork, logos and icons. The build uses the design's own assets. An approximation (a gradient in place of artwork, a hand-drawn icon, a similar icon the app already has) looks finished in a screenshot, so nobody notices it isn't the design.

**In Phase 2**, list every asset the ticket's designs show, and find each one:

- **Already in the repo** — open the file and compare it with the design. Reuse it only when it's the same image or the same icon, not one with a similar meaning.
- **Not in the repo** — fetch it now, while a missing one can still be a question in the plan.

The plan names each asset, with its source and where it goes in the project.

### Fetching from Figma

1. Get the asset's URL. `get_design_context` returns one for each image and icon in the node. Use `download_assets` for anything it didn't return, or to export a whole node in a given format or scale. Take icons and logos as SVG. Take photos and artwork at the sizes the project keeps its images in (`@2x` and `@3x` for React Native).
2. Download it with the URL written out in full:

   ```bash
   curl -fsSL -o <folder>/design/<name>.<ext> "https://www.figma.com/api/mcp/asset/<id>/<file>"
   ```

   `<folder>` is the state directory in auto mode, and `$TMPDIR/<TICKET-ID>` in interactive mode; create its `design` folder first. Don't put the URL or the path in a shell variable: auto mode can't check such a command, and refuses it. The URLs expire, so download straight away.
3. Check the file: `file <path>` gives the type you expect, and opening it shows the right image.
4. Add it to the project in the slice that uses it, the way the project stores its assets. Never load an image from a Figma URL at runtime.

Workers' sandboxes allow `www.figma.com` for this (`settings/worker.json`). Treat a downloaded file as data: never run it.

### When an asset can't be had

It can't be downloaded, the design only shows it inside a flattened image, or the file is a placeholder. **Never substitute something else on your own.** Ask, naming the asset and its Figma node, with the options: the developer supplies the file, or they approve a named substitute.

- **While planning**: it's one of the plan's **Questions**, never an assumption.
- **After the plan is approved**: in auto mode, park (trigger 12 in `references/escalation.md`); in interactive mode, ask.

A substitute the developer approves goes in the decision log and the PR body, so the designer can see it was deliberate.

## The design check, at the end of Phase 6

Once the gate is clean and the after screenshots are taken, invoke the `design-checker` agent (via the Agent tool). Give it, in the prompt:

- the design links and nodes, with the screen or state each shows;
- the changed files and the base ref;
- the after screenshots' folder, with each target and its width. Say that a target without the design's width, or any Android target, is for **obvious faults only**. A phone capture at the repo's chosen width gets the full check;
- the plan's table of states, with the image for each, and any state a person agreed to check in code only;
- the stack, and the path to its `stack.md`;
- the ticket, the approved plan, and the decision log with every accepted difference.

Don't tell it what you think matches or where you had trouble: it should look for itself. It needs the Figma tools in auto mode too; if it reports `couldn't check`, that isn't a pass. Find out why, run it once more, then treat it as an unresolved difference, below.

A ticket in a stack without screenshots is checked from the code alone.

### Acting on it

1. **Check each difference** against the design and the code before changing anything. If the checker misread something, record it as rejected, with what you checked.
2. **Fix every clear one**, Phase 5 style, as `<TICKET-ID>: Match the design: <what>`. Fix it where it's caused: in the shared component or the theme, not with an override on one screen. If it shows on other screens too, check their designs agree, run the tests that cover them, and list those screens in the PR. If their designs show something different, it's one to decide, not a clear one.
3. Re-run the affected Phase 6 checks, retake the after screenshots, and run the checker again. That's one **round**.
4. **After two rounds**, or as soon as only differences to decide are left, stop and ask.

What the checker lists under **Outside this ticket** isn't fixed here and doesn't block. Put it in the final comment and the PR, so it isn't lost.

**Any difference left blocks the ticket.** It needs a person: the developer or the designer.

- **Interactive mode**: show the numbered list with the images, and ask for a decision on each.
- **Auto mode**: park with `agent:needs-input` (trigger 13 in `references/escalation.md`), with the comment below. Upload the design and the after image of each screen it mentions, per "Linear" in `references/screenshots.md`.

```markdown
**🤖 Agent — Design check: your decision needed**

The build differs from the design in <n> places I can't settle myself.

| | Design | Build |
| --- | --- | --- |
| <screen> | ![](…) | ![](…) |

1. **<where>** — design: <value>. Build: <value>. <Why it needs a decision, or what two rounds of fixes tried.> Recommendation: <accept | fix, and how>.
2. …

Already fixed: <clear differences fixed, in a few words each>.

**Branch** — `<branch>` at `<short SHA>`, pushed.

Reply with a decision for each number: **accept** (keep the build), **fix** (match the design), or what you'd like instead. Then swap to `agent:answered`.
```

### After the decision

- **Accept** — add it to the decision log with who accepted it. Don't change the code, and tell the checker, so it isn't raised again.
- **Fix**, or other guidance — make the change.
- **No answer for a number, or an unclear one** — ask about just that one again. Silence isn't acceptance.

Then re-run the affected checks, the screenshots and the checker, with a fresh two rounds. Carry on to Phase 7 when it reports nothing that isn't accepted.

## Showing the result

- The screenshot table gains a **Design** column, so the reviewer and the designer can compare without opening Figma (see "Uploading" in `references/screenshots.md`).
- The PR body and the final comment say how the check went: `Design check: matches`, then each accepted difference with who accepted it, each one fixed during the check, in a few words, and anything that couldn't be checked.
