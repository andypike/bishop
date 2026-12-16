# Ruby on Rails

- **ID**: `rails` — also its Linear label, `stack:rails`, and its name in a feature document's `Stacks:` line.
- **Layer**: `backend`

## Detection

A repo is Rails when its root has both:

- a `Gemfile` that lists the `rails` gem (or a `Gemfile.lock` with a `rails (` entry);
- `config/application.rb`.

## Sensitive changes

Changes that need a developer's say-so when the approved plan didn't include them (escalation trigger 4 in `references/escalation.md`), on top of the ones every stack shares:

- a migration.

## Deployment tasks

What has to run when merged work is deployed, beyond deploying the code: database migrations, rake tasks, data backfills, and new environment variables or credentials.

- Write each as it runs on the deployed app: `bin/rails db:migrate`, `bin/rails <task>`.
- `bin/rails db:migrate` comes first in the feature's list, since other tasks usually depend on the schema.
- In Phase 8, check the list against the diff: every migration and new rake task in it is listed.

## Screenshots

Per [`references/screenshots.md`](../../references/screenshots.md); setup and capture are in "Screenshots" in [`environment.md`](./environment.md).

- **UI paths**: `app/views`, `app/components`, `app/helpers`, `app/presenters`, `app/assets/stylesheets`, `app/assets/tailwind`, `app/javascript`, `config/locales`.
- **Targets**: `browser`, a headless Chromium, which captures two views:
  - `desktop` at 1440×900;
  - `mobile` at 390×844, or at the repo's `width`.

  When the ticket's designs are another width, the matching view uses theirs, per "Screen width" in `references/screenshots.md`.

  Each view captures the full page height.
- **When not to capture**: nothing beyond the generic rules. A journey's data comes from factories (or fixtures) in the test database, so a screen needs nothing on any server.

## Design

Per [`references/design.md`](../../references/design.md). Where visual values live, and what to follow when reading them:

- **Values** are in the classes on the markup (views, partials, ViewComponents) and the stylesheets. With Tailwind, the theme is in its CSS `@theme` block or `tailwind.config.js`: follow a class to the value it has in this project, since the theme can override the defaults.
- **Computed styles settle it.** Inherited styles, the browser's defaults and class order all change what's rendered. When the markup doesn't settle a value, read the computed style in the screenshot journey's browser.
- **Widths.** A design usually covers one phone and one desktop width. Compare each with the view captured at its width, and don't report what happens between them unless the design shows it.

## Web guidance

Per [`references/web-guidance.md`](../../references/web-guidance.md).

- **Web paths**: the UI paths above, except `config/locales`.
- **Adapting the guides**: they're written in plain HTML, CSS and JavaScript, which suits server-rendered views. Put the markup in the view, partial or component, any JavaScript in a Stimulus controller, and styles in the project's CSS (Tailwind utilities, when the project uses Tailwind). A polyfill is a new importmap pin or package, so a new dependency (see "New dependencies" there).
- **Testing**: feature specs under `rack_test` run no JavaScript and apply no CSS, so they can't open a `<dialog>`, show a popover, or check anything else the browser does itself. Spec what the server does (the request, the response, what's saved); when the plan relies on browser behaviour that only a JavaScript-capable driver can check, the plan says how it's checked: a spec on the project's JavaScript driver if it has one, or the screenshots journey.

## Architecture

How `references/architecture.md` applies to a Rails feature.

**Style guide sections** — walk these against the feature, and record in the document's **Style guide** section how each one shapes the design:

- **Controllers** — which resources and RESTful routes the feature adds; a custom verb action is a missing resource.
- **Models & Domain Objects** — the domain nouns; which operations are commands in `app/commands`; which concepts deserve a PORO rather than growing an existing model.
- **Database & Migrations** — tables, columns, constraints, defaults, and which queries need a query object.
- **Security** — authentication, what each query is scoped to, and any public endpoints.
- **Views & Presenters** — which screens need a presenter.
- **User-facing Copy** — the i18n scopes the feature's classes use.

**Shared files** — files every ticket may edit, which get a convention instead of an owner: `config/routes.rb`, locale files, `db/schema.rb`, shared concerns, and migrations (one per ticket that changes the schema; the tables each ticket owns).

**Diagrams** — a data model `erDiagram` whenever the feature changes the schema; a request flow `flowchart` from route to controller to command, models, jobs, and external services whenever the feature adds more than one component per request.

**Example components**, as the document's Components table lists them:

| Component | Layer | Responsibility | Introduced by |
| --- | --- | --- | --- |
| `ExportsController` | controller | create and download exports | ENG-1234 |
| `ExportOrders` | command (`app/commands`) | builds and stores one export | ENG-1234 |
