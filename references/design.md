# Design

How a ticket uses its designs, for every stack whose tickets link to any: Figma files, coded prototypes, images or PDFs.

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
