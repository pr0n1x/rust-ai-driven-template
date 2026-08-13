# Agent guide

<!-- TEMPLATE: open with one short paragraph — what the project is and does. -->

**Read [PLAN.md](./PLAN.md) for the current architecture and decisions.** It
is the source of truth; this file only covers conventions. The plan is still
evolving — treat its decisions as the current direction, not as immutable.
<!-- TEMPLATE: keep one source-of-truth design doc; rename or drop the pointer
     if the project tracks decisions elsewhere. -->

## Stack

Rust (Tokio) for the core; all js code lives in the `js` subdirectory.
<!-- TEMPLATE: name the real stack — database, frameworks, external services. -->

## JavaScript

- These root conventions apply project-wide, `js/` included.
- For code under `js/`, also follow [js/AGENTS.md](./js/AGENTS.md); its rules
  are scoped to `js/` and never affect code outside it.

## Code & architecture

- rustfmt + clippy clean; comments only for the non-obvious *why*.
- **Never comment about a removed or redesigned implementation.** When a
  change deletes or avoids something, the comment either goes entirely or
  states the surviving constraint positively — no clause whose referent is
  the removed thing ("without X…", "X would have…"). The rare justified
  case is when a reader of only the current code would *obviously expect*
  the absent thing and needs to know its absence is deliberate.
- No magic values: name non-trivial literals (timeouts, retries, limits, sizes,
  ports, sentinel strings) as a `const` with a doc comment on the *why*, rather
  than inlining them.
- **Never discard a result with `let _ = …` in production code.** Dropping a
  `Result` (or any `#[must_use]`) that way silently swallows failures. Handle it:
  `?`, `match`, `if let Err(error) = …` with a log, or `select!`/explicit control
  flow. If a value is genuinely irrelevant, that's a smell worth a second look,
  not a `_`. (Acceptable in tests or throwaway/experimental code.)
- **Avoid `async_trait` where avoidable** — the language has the
  instruments: native `async fn` in traits, RPITIT, or a plain method
  returning a boxed future/stream where object safety demands it. Reach for
  the macro only when a dyn-safe trait genuinely needs an `async fn` shape
  none of those express.
- **Prefer `impl Trait` in argument position over a named generic parameter**
  when the type appears only in the arguments (`fn record(db: &impl
  ConnectionTrait, …)`, not `fn record<C: ConnectionTrait>(db: &C, …)`). A
  named parameter is warranted only when something needs the name: the return
  type mentions it, two arguments must share it, or callers turbofish it.
- `Snafu` in libraries, `eyre` at binary edges; `tracing` for logs. When both
  appear in one binary, follow these rules:
  - **Never `use eyre::Result`.** The default `Result` in any scope is
    `std::result::Result`; a function returning an eyre result spells it
    `eyre::Result<T>` explicitly, so the two-flavoured error story stays visible.
  - **Wrap to keep the source.** At each boundary, add context with `wrap_err` /
    `wrap_err_with` (or a `Snafu` variant) so a failure carries where it came from.
  - **Wrap via the project's `eyre-wrap` shim, not `eyre::WrapErr`.** eyre's
    `WrapErr` also defines `context`/`with_context`, which collide with
    `snafu::ResultExt`; a tiny project-local crate that re-exports only
    `wrap_err*` lets snafu's `context` selectors and eyre wrapping coexist in
    one module.
  - **Prefer an explicit `Err(...)` over `.fail()` on a `*Snafu` selector type**.
  - **Prefer explicit `map_err(...)` over snafu::ResultExt::context**.
  - **Prefer explicit `ok_or(...)` over snafu::OptionExt::context**. `ok_or(...)`
    is fine for compact error types (it constructs the error even on the `Some`
    path); in other cases prefer `ok_or_else(...)`.
- Graceful shutdown follows the **cancellation convention** documented in
  the [`termicy`](https://docs.rs/termicy) crate — read its crate-level docs
  before touching async lifecycle code. The two rules that bind every change:
  **every binary MUST die promptly on SIGINT/SIGTERM, whatever it is doing**
  (needing SIGKILL is a BUG), and **prefer `Cancellable::until_cancelled` over
  a two-branch `select!`** whose only job is racing work against the
  cancellation signal.
- Migrations are append-only **after the first real deployment**. Pre-deploy,
  edit the existing migration files in place instead of stacking corrective
  ones.
- **The migration crate's `tests/` is only for complex DB-resident logic** —
  triggers, trigger-maintained timelines, exclusion constraints. Everything
  else belongs to the crate that owns the code: a hand-assembled statement
  is tested next to the function that builds it, with the migrator as a
  dev-dependency when the test needs the schema.
- Don't test what the database already guarantees (a CHECK, an FK cascade,
  that an upsert upserts) — that tests the database engine. And never retype
  a shipped query into a test: it then only proves the engine runs the copy,
  and it passes happily while the real query drifts. Call the shipped code,
  or don't write the test.
- Architectural decisions and the implementation plan live in [PLAN.md](./PLAN.md).

## Working rules

- **Temp files: never `/tmp`.** `/tmp` is usually on the root filesystem, and
  filling it causes annoying system-wide problems during work. Write
  scratch/temporary files under the project's own `tmp/` or `workdir/tmp/`, or a
  project-named folder under `~/tmp/` (e.g. `~/tmp/<project>-scratch/`). Never
  scatter individual files directly in `/tmp` or `~/tmp`.

## Situational guides

Read the matching guide from `agents/` before working in its area:

- [agents/multi-agent.md](./agents/multi-agent.md) — a task split across
  parallel agents in worktrees: item specs, ownership, waves, what agents
  may and may not do.
- [agents/compose.md](./agents/compose.md) — the dev environment (docker
  compose contexts, tiers) and building/deploying releases.
- [agents/browser.md](./agents/browser.md) — viewing or sharing web pages
  through the `agent-browser` CLI.
<!-- TEMPLATE: add project-specific guides (browser tooling, data helpers,
     …) as they emerge — one line per guide naming its trigger, so an
     agent knows when it must read it. -->

## Git & commits

- **Every commit must be explicitly approved by the user.** Never commit on
  your own initiative — not after finishing a change, not "to checkpoint", not
  because a task looks done. Stage and propose, then wait for the user to say so.
- Don't auto-commit/push; ask first. Never force-push, never `--no-verify`.
- Never add AI co-authoring (no `Co-Authored-By: Claude ...` trailers, no AI
  attribution anywhere in the message).
- Don't wrap commit messages in `"$(cat <<'EOF' ... EOF)"` subshell heredocs.
  Use plain `-m "subject" -m "body"` (or `-F` from a file). The heredoc form
  is only justified when shell variable interpolation is actually required.
- Use `just` for linting and compilation checking. Before committing, run
  `just p` (alias for `just prepare`) — it chains `cargo check` + `cargo
  clippy -D warnings` + `cargo fmt --check` + `cargo machete` + `cargo test`.
