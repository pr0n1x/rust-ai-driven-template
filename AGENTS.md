# Agent guide

<!-- TEMPLATE: open with one short paragraph — what the project is and does. -->

**Read [ARCHITECTURE.md](./ARCHITECTURE.md) before starting work.** It is the
brief account of what the project is, its parts and how they fit; this
file only covers conventions. [PLAN.md](./PLAN.md) is the implementation
plan — what gets built, in what order, what is left — and holds no design;
a finished phase is cut from it. Both are still evolving — treat them as
the current direction, not as immutable. `ARCHITECTURE.md`, `PLAN.md`,
`README.md` and `docs/` state things as they stand and never carry a
decision in the spec-driven sense — no date, no who-decided, no rejected
alternatives, no supersession, no "dropped" or "resolved on" note. That
record is the decision log of the change that settled it, under
`openspec/changes/` and its archive; a doc may link to the change, nothing
more.
Behaviour requirements — the behaviour of one part and the behaviour agreed
between parts alike — live in `openspec/specs/`; a requirement may lead the
code, and PLAN.md says what is built. Work in progress is in
`openspec/changes/` (see [agents/task-workflow.md](./agents/task-workflow.md)).

## Stack

Rust (Tokio); docker compose, driven through
[stacx](https://github.com/pr0n1x/stacx) contexts, for the dev environment.
<!-- TEMPLATE: name the real stack — database, message broker, external
     services. -->

## Agent skills

- Reusable skills live in `.agents/skills/`, which opencode and Codex
  discover directly. Claude Code entries in `.claude/skills/` are relative
  symlinks to those directories. Edit the shared target to update every
  agent.
- A skill is loaded by name with the agent's skill tool — in opencode, the
  `skill` tool. The names are the directory names under `.agents/skills/`.
- After installing any new project skill for any agent, inspect it for
  compatibility and synchronize it whenever reusable. Keep one canonical
  copy in `.agents/skills/` with a relative Claude symlink; a copy an
  installer left in `.opencode/skills/` is moved there and gets no link
  back, since opencode reads `.agents/skills/` itself.
  Preview with `python3 scripts/sync-agent-skills.py`, then use `--apply` after
  checking portability. Provider-specific skills stay separate; use
  `--skip <skill>` and document why they cannot be shared.
- A skill that ships inside a vendored submodule (stacx's, at
  `stack/context/skills/stacx`) is not copied: its `.agents/skills/` entry is
  a relative symlink into the checkout, the sync script reads it through the
  link, and `git submodule update --remote` updates it.
- OpenSpec artifacts are owned by `openspec update` and are outside skill
  synchronization. Keep `openspec-*` skills as real, separate directories in
  `.opencode/skills/`, `.claude/skills/` and `.agents/skills/`; each tool
  gets its own generated command syntax (`/opsx-propose` in opencode,
  `/opsx:propose` in Claude Code). In opencode the `.opencode/skills/` copy
  is the one loaded. Provider-owned skills must never be symlinked between agents.

- A review of one agent's work by the other harness runs through the
  `xreview-claudex` skill: Claude Code and Codex take turns appending to the
  change's review log, `review-log.md` beside its `decision-log.md`, which
  holds the findings and the answers and names whose move it is. Each turn
  is a commit on a task branch, so the history reads work → review → fix →
  review. The user starts it in Claude Code; like a decision log the
  review log is append-only and read by entry — `just reviews <change>`
  lists it, `just review <change> <id>...` prints the entries named.

### Rust skills

The Rust conventions that apply only to one kind of work are skills, loaded
when that work starts. **Load the matching skill before writing the code**,
not after a review points at it:

| Skill | Load it before |
|---|---|
| `rust-code-style` | writing or reviewing any Rust in this workspace: layout, signatures, constants, comments |
| `rust-errors` | defining an error type, adding a fallible boundary, wrapping or logging an error |
| `rust-async-lifecycle` | spawning a task, writing a loop that waits, touching startup or shutdown, handling a signal |
| `rust-testing` | adding or moving a test, or deciding what is worth one |

## Code & architecture

These hold for every line of Rust, with no skill loaded:

- rustfmt + clippy clean; comments only for the non-obvious *why*.
- **Use nightly rustfmt via `just fmt` and `just lint-fmt`.**
- **Never comment about a removed or redesigned implementation.** When a
  change deletes or avoids something, the comment either goes entirely or
  states the surviving constraint positively — no clause whose referent is
  the removed thing ("without X…", "X would have…"). The rare justified
  case is when a reader of only the current code would *obviously expect*
  the absent thing and needs to know its absence is deliberate.
- No magic values: name non-trivial literals (timeouts, retries, limits, sizes,
  ports, sentinel strings) as a `const` with a doc comment on
  the *why*, rather than inlining them.
- **Never discard a result with `let _ = …` in production code.** Handle it:
  `?`, `match`, `if let Err(error) = …` with a log, or explicit control flow.
- `thiserror` in libraries, `eyre` at binary edges; `tracing` for logs
  (`rust-errors`). A variant takes a lower error with `#[from]` or, when it
  carries a fact of its own, is built with `map_err`. No `context` method.
- **Every binary MUST die promptly on SIGINT/SIGTERM, whatever it is doing**
  — needing SIGKILL is a BUG (`rust-async-lifecycle`).
- The architecture in brief lives in [ARCHITECTURE.md](./ARCHITECTURE.md),
  the behaviour agreed between parts in `openspec/specs/`, the
  implementation plan in [PLAN.md](./PLAN.md), each stated as it stands;
  the decisions behind them live in the decision logs of the changes that
  made them.
- **`docs/` is source code.** A change to a component's behaviour,
  configuration or operational surface updates its doc under `docs/` in the
  same commit; the behaviour requirements live in `openspec/specs/`, the
  narrative and the why in `docs/`.

## Working rules

- **Temporary files and experiments:** prefer a dedicated task subdirectory
  under `workdir/` in the **current worktree**, for example
  `workdir/tmp/<task-name>/`. Keep scratch scripts, experimental clones, logs,
  captured transcripts and throwaway build artifacts together there. When
  worktree-local storage is unsuitable, use a dedicated task subdirectory
  under `~/tmp/`. Never use `/tmp` or scatter temporary files directly in
  either storage root; `/tmp` lives on the size-limited root filesystem.
  <!-- TEMPLATE: name the project's own fallback directory if it has one. -->

- **Decision logs are read by entry, never whole.** A change's
  `design.md` is the current state; its `decision-log.md` is append-only
  and mostly history. `just decisions <change>` lists a log's entries with
  their status, `just decision <change> <id>...` prints the ones named.
  This holds in every OpenSpec workflow, including where a skill says to
  read all of a change's artifacts; the whole log is read only when the
  user asks. The rule in full is in
  [agents/task-workflow.md](./agents/task-workflow.md).

## Situational guides

Read the matching guide from `agents/` before working in its area:

- [agents/task-workflow.md](./agents/task-workflow.md) — how work moves
  from an idea to a merged commit: the OpenSpec change (`backlog → in work →
  archive`), the design kind of change and what it may deliver, base vs
  task branches, commits, and a task split across parallel agents in
  worktrees (subtask specs, ownership, waves, what agents may and may not
  do).
- [agents/compose.md](./agents/compose.md) — the dev environment (docker
  compose contexts, tiers) and building/deploying releases.
- [agents/browser.md](./agents/browser.md) — viewing or sharing web pages
  through the `agent-browser` CLI.
<!-- TEMPLATE: add project-specific guides as they emerge — one line per
     guide naming its trigger, so an agent knows when it must read it. -->

## Git & commits

- **A completed task in its own branch/worktree may be integrated into
  `develop` without another approval: rebase onto current `develop`, squash
  its unlanded work into one commit, run `just p`, then fast-forward.**
  Completion is verified against the specified task/subtask scope and required
  checks. Direct commits on `develop`, unfinished work, and every advance of
  `main`/`master` still require explicit user approval. Task-branch commits
  remain autonomous. Published base history is never rewritten.
  A completed change merged into `main`, `master` or `develop` is considered
  archived; a completed subtask does not archive its unfinished parent.
  Verify integration from Git history and remove completed task worktrees and
  branches. History stays linear; never create a merge commit. The full rules
  are in [agents/task-workflow.md](./agents/task-workflow.md).
- Pushes and deployments require explicit user authorization. Never force-push
  or use `--no-verify`.
- `main` only moves onto a commit the user has signed; commits on `develop`
  and on task branches are unsigned. Signing is the user's act — never pass
  `-S`, never work around the guard hook (`.githooks/reference-transaction`,
  enabled once per clone with `just git-hooks`).
- Never add AI co-authoring (no `Co-Authored-By: Claude ...` trailers, no AI
  attribution anywhere in the message).
- Don't wrap commit messages in `"$(cat <<'EOF' ... EOF)"` subshell heredocs.
  Use plain `-m "subject" -m "body"` (or `-F` from a file). The heredoc form
  is only justified when shell variable interpolation is actually required.
- Use `just` for linting and compilation checking. Before committing, run
  `just p` (alias for `just prepare`) — it chains `cargo check` + `cargo
  clippy -D warnings` + `cargo fmt --check` + `cargo machete` + `cargo test`
  + `spec-check`
  (the project OpenSpec schema, then `openspec validate --strict` over the
  specs and every specified OpenSpec change, each of which must carry its
  decision log) + `api-lint`.
