# projname — architecture

<!-- TEMPLATE: the brief account an agent reads before starting work: what
     the project is, its parts, what each is for and how they fit. State
     things as they stand — no decisions, dates or rejected alternatives;
     those live in the decision logs under openspec/changes/. -->

## Context

## Principles

## Components

| Part | Where | What it is for |
|---|---|---|
| eyre-wrap | `crates/eyre-wrap` | `wrap_err` without eyre's `context` aliases, so eyre and snafu share a module |

## Project layout

| Path | Holds |
|---|---|
| `crates/` | the Rust workspace |
| `api/` | interface definitions, in their native formats |
| `openspec/` | behaviour requirements (`specs/`) and the changes in work (`changes/`) |
| `docs/` | narrative documentation of components as they run |
| `agents/` | situational guides for agents |
| `stack/`, `compose*.yml`, `just/` | the dev runtime ([docs/dev-runtime.md](docs/dev-runtime.md)) |
