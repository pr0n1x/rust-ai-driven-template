# Agent Playbook (Codex / Claude Code / Cursor)

Repository-specific rules for coding agents working in this repo.

## 1) Repo Facts

- Source of truth for runtime/tool versions: `package.json`.
- Package manager: use `pnpm`. Do not introduce a new lockfile.
- TypeScript baseline: strict mode, ES2022, bundler module resolution, isolated modules, no emit.
- Lint/format: Biome.

## 2) Read Before Non-Trivial Work

- `CONVENTION.md`
- `package.json` scripts
- relevant local `tsconfig.json` or `tsconfig*.json` files first, plus `packages/typescript-config/*.json` when touching config, build, or TS setup

You do not need to re-read the full config set for every tiny task if the summarized invariants below are enough.

## 3) Required Invariants

- Respect architecture boundaries and dependency direction from `CONVENTION.md`.
- Export public APIs through `index.ts` barrels.
- Avoid deep imports when a public `index.ts` exists, except explicit `internal/` modules.
- Do not introduce circular dependencies. Use `pnpm check:circular`.
- No `any`, no non-null assertion `!`, no parameter reassignment.
- Use `import type` where applicable.
- Keep compatibility with ES2022 and any repo-defined platform targets.

## 4) Workflow

1. Define the goal, acceptance criteria, scope boundaries, and affected packages/layers.
2. Keep the diff minimal. Do not refactor adjacent code without a task-driven reason.
3. After each edited file, run `biome check --write <file>` if the repo hook did not already do it.
4. Final verification:
   - code, config, build-graph, or tooling changes: run `pnpm verify -- <changed files...>`
   - docs, notes, or agent-only changes: full verification may be skipped, but say so explicitly
   - use `pnpm verify:full` when in doubt or for dependency/config-wide changes
5. Report changed files, behavior, verification, and remaining risks or follow-ups.

## 5) Testing

- Add or update tests for meaningful functionality changes.
- Follow existing repo conventions for test placement and naming from `CONVENTION.md`.

## 6) Multi-Agent

- The coordinating agent owns planning, shared files, integration, and final verification.
- Delegate only disjoint write sets by file, package, or module boundary.
- Shared barrels, root configs, and merge points stay with the coordinator unless explicitly assigned.

## 7) Dependencies

- Do not add or update dependencies without justification on maintenance, license, security, and size/transitive impact.

## 8) Skills

- Reuse matching skills from `.agents/skills/*` when they fit the task.
