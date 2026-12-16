# Ticket Template

The structure `feature-planning` uses for each ticket it creates and for the feature document. Tickets are written to be picked up by `ticket-workflow`, so they're shaped around what that workflow reads in Phase 1 and checks against in Phase 7 (correctness check).

## What makes a good ticket

- **A vertical slice, within one stack.** Each ticket delivers a thin end-to-end piece of behaviour — whatever layers that behaviour needs in its stack (for Rails: schema, model, controller, view), and their tests — rather than one technical layer. Someone should be able to demo or QA it on its own. When a feature spans stacks, a piece of behaviour that needs both becomes a backend ticket and an app ticket, joined by the architecture document's API contract (see `references/architecture.md`): each is a vertical slice of its own stack, and a backend ticket is QA'd through its API. The backend ticket comes first, and the app ticket is blocked by it.
- **A single task.** One branch, one reviewable PR, one `ticket-workflow` run. If the acceptance criteria describe two independent things a user could do, it's probably two tickets.
- **Thin first.** The first slice is the narrowest working path through the feature (happy path, one role, minimal fields). Later slices add variations, edge cases, and polish on top.
- **No layer-only tickets by default.** Don't split out "add the migration" or "build the model" on their own — fold the groundwork a slice needs into that slice. The exception is genuinely standalone groundwork that is large or risky on its own (e.g. a backfill on a big table, a new external integration) — call it out as such and agree it with the user.
- **Agrees with its design.** The words and the design say the same thing. An agent builds what the words say, so a wrong order or a missing link in the text gets built, however clear the picture is. Link exact nodes, not a page or a whole file.
- **Self-contained.** It makes sense without reading the feature document; it links to that document for wider context, and to the architecture document for the shared design it builds against.
- **Blocked-by only when real.** Add a dependency only when one ticket can't be built without the other already existing — not just because it's later in the working order.

## Stack label

Every ticket carries the `stack:<id>` label of the stack it's built in (see `references/stack-selection.md`). It's the only label `feature-planning` sets, except when the ticket's stack has several repos in the `Stacks:` line and the ticket is for one other than the default: then it also carries that repo's `repo:<name>` label.

## Ticket description

Use this structure for the Linear issue description (markdown). Omit a section only if it would genuinely be empty.

```markdown
## Context

Why this ticket exists and where it fits in the feature, in two or three sentences.

Part of: [<Feature document title>](<feature document URL>)
Architecture: [<Feature name> — Architecture](<architecture document URL>)

## Gaps

List outstanding questions and gaps that need resolving before work on the ticket can begin.

## Behaviour

What the user (or system) can do once this ships. Plain language, specific — roles, inputs, what happens, what they see.

## Design

Only for a ticket that builds or changes UI, in a project with designs (see `references/design.md`).

| Screen or component | State | Design node |
| --- | --- | --- |
| <name> | <default, empty, error, done, …> | <link to the exact node> |

- **Order and defaults**: <the order of items, what's open or selected at first, and what changes either>
- **Motion**: <what moves, when and how; or "none">
- **Assets**: <images and icons the app doesn't have yet>
- **Components**: <each design component, and the code component that implements it, from the architecture document>
- **Agreed differences**: <anything deliberately unlike the design, and who agreed it; or "none">

## Acceptance criteria

- [ ] Observable, checkable statements of done — one behaviour each.
- [ ] Include the error, empty, and permission cases that belong to this slice.
- [ ] For a ticket with a Design section: every screen and state listed there matches its design, apart from the agreed differences.

## Out of scope

- Things a reader might reasonably expect here but that are deliberately left to another ticket (name it) or deferred.

## Technical notes

- The architecture components this ticket introduces or uses, by their names in the architecture document.
- Relevant existing files, models, and patterns found during investigation.
- Risks or open questions to settle during this ticket's own clarification phase.
- Guidance, not a prescribed implementation — the approach is decided when the ticket is worked.

## Sources

- The parts of the supplied material (brief, notes, prototypes, designs) that apply to this ticket, quoted or linked.
```

## Feature document

The Linear document created in the project, linked from every ticket.

```markdown
# <Feature name>

Epic branch: epic/<feature_snake_name>
Stacks: <stack ID> — <GitHub owner/repo>
Designs: <Figma file or other link, or none>
Architecture: [<Feature name> — Architecture](<architecture document URL>)

## Summary

What the feature is, who it's for, and why — from the brief.

## Sources

- Each piece of supplied material, with a link or a short description of what it was (e.g. "Kickoff meeting notes, 2026-10-01").

## Decisions

- The feature decision log from planning: what was decided and why, including scope calls.

## Tickets

| Ticket | Title | Blocked by |
| --- | --- | --- |
| ENG-1234 | ... | — |

## Out of scope / deferred

- Everything explicitly left out of this feature, so it isn't lost.

## Deployment tasks

```
None yet.
```
```

### Deployment tasks

Everything that has to be run when the feature's merged work is deployed, beyond deploying the code. What counts, how each step is written, and anything that must come first are in "Deployment tasks" in the stack's `stack.md` (for Rails: migrations, rake tasks and data backfills, with `bin/rails db:migrate` first). It's one deduplicated list for the whole feature (one per repo, for a feature spanning repos), built up as tickets merge, so whoever deploys runs it top to bottom.

- **One command per line**, written as it runs on the deployed app, never with a Docker or worker prefix. A step that isn't a command (a new environment variable or credential) is one short line saying what to set, without its value.
- **No duplicates.** A line already in the list isn't added again: a command appears once, however many tickets need it.
- **Order.** Anything the stack says comes first goes first; everything else follows in the order tickets merged.
- **Only merged work.** A ticket's tasks are added when it reaches QA or Done, not when its PR opens: an unmerged PR has nothing to deploy.
- **One list per repo** when the `Stacks:` line names more than one: a `### <owner/repo>` heading for each, since each repo deploys separately. When one repo's work depends on another's being deployed first (an app relying on a new API endpoint), its list says so, per the stack's deployment tasks.
- **After a deploy**, the developer removes the lines that were run. A later ticket adds a command again if it needs it again.

In auto mode only the orchestrator writes this section (see `skills/orchestrate/SKILL.md`): workers run in parallel, and one writer means no edit overwrites another. Workers record their own ticket's tasks instead, per `skills/ticket-workflow/SKILL.md`.

## BAU document

A **BAU project** is a long-lived Linear project of small maintenance tickets and enhancements, with `BAU` as a whole word in its name, in any case (`Shop BAU`, `bau – Admin`). It never finishes, so its work goes into **batches** instead of one epic: each batch has its own epic branch, and closes when its tickets are done (see "BAU projects" in `references/git.md`).

A BAU project has a short **BAU document** in place of a feature document, and no architecture document: its tickets are unrelated, so there's no shared design to build against. Preflight creates the document when it's missing (see `references/preflight.md`). Wherever the workflows read the feature document's `Stacks:` line or write its **Deployment tasks**, a BAU project uses this document instead.

```markdown
# <Project name>

Type: BAU
Stacks: <stack ID> — <GitHub owner/repo>
Designs: <Figma file or other link, or none>

## Summary

What the project covers, in a sentence or two.

## Batches

### epic/<project_snake_name>_<YYYY-MM-DD> — open

Started: <YYYY-MM-DD>
Tickets: ENG-1240, ENG-1243

#### Deployment tasks

```
None yet.
```
```

- **One section per batch**, newest last. The orchestrator appends a section when it opens a batch, adds each ticket it claims to the `Tickets:` line, and changes `open` to `finished <YYYY-MM-DD>` when the batch closes. Earlier batches stay as the record of what went out together.
- **The open batch** is the one section headed `— open`. There's at most one.
- **Deployment tasks** follow the rules above, but per batch: each batch's list holds only its own tickets' tasks, since each batch's epic is deployed on its own.
