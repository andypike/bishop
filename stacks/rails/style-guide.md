# Rails Style Guide

This is the single style guide `bishop` applies across every project it's used on — not one guide per codebase. It's a living document: tune it whenever a code review surfaces something you'd rather see written differently. As it matures, you should need to review less and less by hand.

Seeded from thoughtbot's Rails AI rules (https://github.com/thoughtbot/guides/tree/main/rails/ai-rules/rules), then edited to taste below. Treat everything here as a starting point to argue with, not gospel.

## General guidance

- Prefer readability over complexity.
- Extract variables and methods where required to improve readability.

## Working in codebases that don't already follow this

Some projects predate this guide and won't meet it. That's expected — the goal is to raise quality as you go, not to block on a codebase's starting point. Two rules when touching existing code:

- New/changed code follows this guide, even if it's locally inconsistent with the surrounding file.
- Don't copy an existing anti-pattern just to "match the file." Matching formatting/naming conventions that are neutral is fine; propagating a real anti-pattern (fat controllers, N+1s, etc.) is not.

## Code Comments

- Code comments are a smell, not a goal. They should be rare. The code, its names, the tests, and the commit message carry the meaning. A comment is the last resort once none of those can.
- Before writing a comment, prefer these in loose order. There's weight to the order, but it's not absolute. Apply each only where it makes sense, and don't force an earlier one when a later one already tells the story (a manufactured extraction is its own smell):
  1. **Rename** — a clearer method, variable, or class name that states the intent.
  2. **Extract** — pull a confusing expression into a well-named method that names the concept. If a whole concept is missing, extract the right PORO/domain class (see Models rules).
  3. **Test** — let a well-written spec tell the story of the behaviour and its edge cases.
  4. **Commit message** — explain the *why* and the history there, not in the source.
- Only then write a comment. Typically when the rationale matters but a commit message is too far removed from the code for someone to find it when they need it.
- Favour explaining *why* over *what* — the code already shows what it does, so restating it is noise. The rare exception is genuinely dense mechanics, e.g. a non-obvious algorithm, where naming what each step does earns its keep.
- No narration, no TODO/changelog/decision-log comments, no commented-out code.

## Controllers

- Controllers handle HTTP only: receive request, delegate to model or command object, return response.
- Avoid long actions, since they often signal business logic that belongs in a model or command object.
- No business logic, calculations, email sending, or multi-object operations in controllers.
- Prefer RESTful routes. Custom verb actions (e.g., `post "activate"`) usually mean a missing noun/resource (e.g., `resource :trial, only: [:create]`).
- Call authorize as the first line of each action body, not in a before_action, so reading an action on its own shows its permission check.

## Database & Migrations

- Always use the `rails generate migration` command to create migration files.
- Use `text` over `string` if length varies significantly with empty string defaults.
- Add `null: false` and database-level defaults where appropriate.
- Wrap multi-record operations in transactions. Use `save!` (bang) inside transactions.
- Keep scopes as one-liners. Complex queries belong in search/query objects.
- When querying for a list of ActiveRecord models do not return unbound result sets. Prefer pagination or fixed limited result size.
- Avoid `.count` in loops, use `counter_cache`.
- Avoid SELECT N+1 querying.

## Models & Domain Objects

- All domain classes live in `app/models/` including ActiveRecord models and POROs.
- Model contain closely related logic not everything to do with that model.
- Commands in `app/commands` contains a single business operation such as `PlaceOrder`
- Commands are simple PORO classes with a `#call` method.
- Encapsulate logic in small private methods within the command so the `#call` method reads as a list of operations
- Name classes after domain nouns, not actions. No `*Service`, `*Manager`, `*Handler` suffixes.
- Predicate methods — any method returning true or false — end in a question mark.
- Use `ActiveModel::Model` for POROs that need validation or form integration.
- Look to identify domain models that can be extracted when an existing model is large.
- Callbacks only for data integrity (normalise fields, set defaults). Never for emails, payments, or external systems.
- Prefer composition over inheritance. Extract behaviour into small, focused objects.
- Avoid feature envy, long parameter lists, case statements on type, and mixin abuse.

## Security

- Never interpolate user input into SQL. Use parameterised queries or `where(key: value)`.
- Always use strong parameters. Never `params.permit!`.
- Scope all queries to the current user or other known root object.
- Every controller must have authentication unless explicitly public.
- Never use `raw`, `html_safe`, or `<%==` with user-supplied data.
- Never skip CSRF verification for browser-facing controllers.
- Filter sensitive params in logs: passwords, tokens, secrets, API keys.
- Use a serializer class to define what is returned when serializing JSON to the client.
- Never redirect to `params[:return_to]` without validation.
- Use array form for system commands: `system("cmd", arg)`, never `system("cmd #{arg}")`.

## Testing

- Must use TDD. Write tests first and follow red, green, refactor.
- Test behaviour, not implementation. Four Phase Test: setup, exercise, verify, teardown.
- Test pyramid: many model/PORO unit specs, some request specs, few system specs.
- Every public method on every model and PORO must have at least one spec.
- Every branch in a conditional must have at least one spec.
- Use `build` / `build_stubbed` over `create` unless persistence is needed.
- Factories: only required attributes with sensible defaults. Start in `spec/factories.rb`.
- Simple explicit behavioral model validation testing per attribute, avoid shoulda testing even if installed.
- WebMock blocks all external HTTP in tests — always stub external requests.
- Never test private methods directly. Never stub the system under test
- Do not add tests to check associations exist, this will be covered implicitly by other tests
- When an expectation's subject needs non-trivial transformation (nested `map`s, chained calls), assign it to a well-named local variable first and assert on that (`filenames = recipients.map { ... }` then `expect(filenames).to eq(...)`) — the expectation line should read as a plain statement of the outcome.
- Use a named subject (`subject(:record) { build(:record) }`), never a bare `subject` — reference the name in every example instead of repeating the build line. Build any dependency the examples need to control via an explicit `let`, not inline.
- Don't pass an explicit `type:` (e.g. `type: :model`) to `RSpec.describe` — RSpec infers it from the spec's directory location (`spec/models/`, `spec/requests/`, etc.), and an explicit type is redundant. Exception: a project-defined custom type used purely to hook into a spec-support module (e.g. a `:presenter` type that includes a `mock_view` helper for `spec/components/**/*_presenter_spec.rb`) isn't inferred from the directory and must stay explicit — check `config.include ..., type: :something` in spec support before assuming a directory-based type applies.
- Model validation specs: always start with one baseline example (`it('is valid with valid attributes') { expect(record).to be_valid }`), then group the rest under a nested `describe '#attribute_name'` block per attribute. Assert only that an error is present for the attribute (`expect(record.errors[:attribute]).to be_present`) — never match the exact error message text, which couples the test to copy rather than behaviour.
- Feature specs target elements by a dedicated `qa-` prefixed class (`qa-license-row`, `qa-license-status`), never by a styling class. A `qa-` class carries no styles — not now, not later. That is the whole point: restyling must never break a spec, and a spec must never pin a design decision in place. Add a `qa-` hook when you need one rather than reaching for a nearby BEM or utility class, and if you find a spec leaning on a styling class, convert it.
- Feature specs: use plain Capybara commands (`visit`, `fill_in`, `click_button`, `expect(page).to have_...`) directly in the body of each example. No page objects, no Given/When/Then-style private helper methods — the point is to read top-to-bottom in one place, not jump between indirection layers. Use `let`/`let!` to share setup across examples instead of repeating it.
- Feature specs: any record that has to appear on the page must exist *before* `visit` — use `let!`, or create it in the example body above the `visit`. A lazy `let` referenced for the first time inside the assertion (or inside a selector helper) is only created after the page has rendered, so the page was built without it and the example fails with a misleading "unable to find" error rather than a wrong-value one. If RuboCop then flags `RSpec/LetSetup` on that `let!`, the fix is to reference the record by name in the example (`have_unchecked_field(other_usage.title)`) rather than by a duplicated magic string — the cop is pointing at a real disconnect between the fixture and the assertion.
- Feature specs run under `rack_test`, which reads the DOM but applies no stylesheet. It honours the `hidden` attribute and inline `display: none`, and treats `<template>` contents as invisible, but knows nothing about CSS classes. So toggle visibility with the `hidden` attribute rather than a class when a spec needs to see the difference — and remember that a purely CSS-level bug (an author `display` rule overriding `[hidden]`, say) cannot be caught by these specs at all.
- Capybara reports a text field with no `value` attribute as `nil`, not `""`, so `have_field(name, with: '')` never matches an empty Rails input. Assert `find_field(name).value` is `blank?` instead.

## Views & Presenters

- Views render data. No calculations, queries, or complex conditionals.
- Use presenters to display logic. Instantiate in controller, use in view.
- Look for an existing partial or component before writing one, and extend it when it's close. Keep a separate one only when the UI is significantly different.
- Extract repeated markup into partials. Pass data via `locals:`, not instance variables.
- Helpers for simple formatting only (dates, currencies). If longer than 5 lines, use a presenter.
- Turbo: return `status: :unprocessable_entity` on failed forms. Keep Stimulus controllers small

## User-facing Copy

- User facing strings can be hardcoded into views if that is the convention of the project.
- Strings a user reads should not be stored in Ruby classes such as controllers (flash messages), commands (error messages), models (validation and blocking reasons), presenters (labels, statuses, empty-state text). They should live in `config/locales/en.yml` and is fetched with `I18n.t`. Never a Ruby constant.
- Constants stay constants when the user never reads them: numbers and limits, arrays and symbol lists, SQL fragments and scope conditions, session keys, CSS class names, enum and column values, file paths, class-name strings. The test is "would a copy change touch this?", not "is it a string?".
- Mirror the class path under a layer namespace so a key is findable from the code and vice versa: `controllers.<controller_path>.<key>`, `commands.<class_path>.<key>`, `models.<class_path>.<key>`, `presenters.<class_path>.<key>`. Group a related set under a sub-key (`models.client_portal/reservation_defaults.blocking_reasons.no_team`).
- Fetch the translation at the point of use, in a small private method named for the message (`def read_only_message`), rather than memoising it into a constant at load time — a constant freezes the lookup before the locale is known.
- Where several messages share one scope, pass `scope:` and a symbol key (`I18n.t(key, scope: 'presenters.foo/bar_presenter')`) instead of repeating the full dotted path in every method.
- Check the project for an existing translation helper before adding a raw `I18n.t` — a `t_controller`-style private method on a base controller is common. If one base class has it and a sibling base class doesn't, extract the helper into a shared concern rather than duplicating it or reaching for the long key.
- When a message is needed in two places (a command refusing the action and a controller guarding against it), expose one public method on the class that owns the message and call it from the other. Don't let a second class learn the first one's translation key, and never duplicate the text.
- Specs assert the literal user-visible text (`expect(command.errors).to include("We haven't assigned a team to your company yet.")`), not `I18n.t` with the same key. A missing key resolves to the same "Translation missing" string on both sides of the expectation, so a key-based assertion passes even when the translation was never added.

## Linting

- A RuboCop offence is a signal to change the code, not the configuration. Never silence a cop with an inline `rubocop:disable` to get a clean run. Editing `.rubocop.yml` is a project-wide decision to raise with the developer, not something to do mid-ticket.
- Unused method arguments take an underscore prefix (`def list_path(_parameters)`), never a `Lint/UnusedMethodArgument` disable. This comes up most in the abstract methods of a template-method base class, where the signature is the contract a subclass implements — keep the argument, mark it unused.
- The rare genuine exception gets an inline disable *with* a comment saying why, and is narrowed to the smallest possible span — a single line where possible, never a whole file.

## Quality gate philosophy

There are no fixed numeric thresholds for coverage, RuboCop, or RubyCritic in this guide — see `references/quality-gates.md` for how baseline-vs-after comparison works instead. This file governs *what good code looks like*; that one governs *how we verify it got better*.
