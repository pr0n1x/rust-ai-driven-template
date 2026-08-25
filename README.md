# rust-ai-driven-template

A skeleton of AI-agent instructions for a Rust (+ JS) project: the
project-agnostic conventions extracted into ready-to-copy files, with
`<!-- TEMPLATE: … -->` markers where a real project fills in its own facts.

## Layout

| File | Role |
|---|---|
| `CLAUDE.md` | Claude Code entrypoint — just points at `AGENTS.md`. |
| `AGENTS.md` | Root conventions: code & architecture rules, working rules, git & commits, and the situational-guides index. |
| `agents/multi-agent.md` | Situational guide: a task split across parallel agents in worktrees. |
| `.claude/settings.json`, `.claude/hooks/worktree-sibling-create.sh` | `WorktreeCreate` hook: Claude Code worktrees land in the sibling `<project>-worktrees/`, folder named after the branch (`task-NNN/<slug>` → `task-NNN-<slug>`). |
| `agents/compose.md` | Situational guide: the compose dev environment and building/deploying. |
| `agents/browser.md`, `envrc/browser.envrc` | Situational guide + direnv fragment for the shared `agent-browser` window (headed, persistent profile, NSS trust, CDP caveats). |
| `docs/dev-runtime.md` | Reference: the build pipeline, compose contexts/tiers, the `.test` zone + local TLS, the justfile layout. |
| `docs/rest-api.md` | Reference: the spec-first (OpenAPI → `rust-axum`) convention for machine-facing HTTP services. |
| `compose.yml` | Base compose skeleton (postgres + caddy) — no single-instance config; contexts add `compose.<ctx>.yml` beside it. |
| `compose.local.dist.yml` | The local tier to copy to gitignored `compose.local.yml`: CoreDNS sidecar on a pinned subnet, container names, caddy port publication. |
| `stack/context/` | The [stacx](https://github.com/pr0n1x/stacx) git submodule: the context-switching compose wrapper (`--cx <ctx>` resolves compose files, env files, profiles and project name per context), its resolver, direnv fragment and shell completion. `stack/compose` links to `context/compose`. |
| `.envrc.example` | The direnv hookup: sources `stack/context/envrc`. |
| `stack/examples/` | Tracked example of the gitignored `context.env` (context + override-tier declaration). |
| `stack/*.dockerfile`, `stack/docker-entrypoint.sh` | The build pipeline: alpine/gnu/scratch production builds keyed by `EXECUTABLE_NAME`, gnu-runtime/gnu-prebuilt for the host-built dev loop. |
| `stack/dns/Corefile`, `stack/caddy/Caddyfile` | The `<ctx>.test` zone as a CoreDNS rewrite table, and the TLS-terminating reverse-proxy skeleton it points at. |
| `stack/windows/` | NRPT scripts behind the `*-win` DNS recipes (untested). |
| `just/compose.just` | `dc-up`/`dc-down`/`dc-wipe`/`dc-context` recipes, all through the wrapper. |
| `just/dns.just` | `bind`/`unbind`/`dns-status` — route the active context's `.test` zone through the CoreDNS sidecar. |
| `just/cert.just` | Local dev CA with X.509 nameConstraints: `cert-root`, `cert <zone>.test` (wildcard leaf), `cert-trust` (system store), `cert-trust-nss` (browser stores). |
| `js/package.json`, `js/pnpm-workspace.yaml`, `js/turbo.json`, `js/biome.json` | pnpm + turbo + biome workspace roots matching the JS rules. |
| `js/packages/typescript-config/` | The shared `@repo/typescript-config` bases (`base`, `nextjs`, `react-library`). |
| `js/tooling/` | `verify-smart.mjs` (changed-files gate behind `pnpm verify`), `biome-after-edit.mjs` (per-file hook), dependency-cruiser config for `check:circular`. |
| `js/CLAUDE.md`, `js/AGENT.md` | JS entrypoints — chain `AGENTS.md` + `CONVENTION.md`. |
| `js/AGENTS.md` | JS repo rules: pnpm, TS baseline, invariants, workflow. |
| `js/CONVENTION.md` | Cross-project JS/TS organization: layers, boundaries, barrels, naming. |
| `js/AI_STYLEGUIDE.md` | How JS/TS code is written and reviewed: type safety, data fetching, retries, security, testing. |
| `justfile`, `just/rust.just` | The `just p` (`prepare`) chain the git rules require: check + clippy + fmt-check + machete + test. |

## Instantiating

1. Copy the files into the new repo root (drop this README).
2. `grep -rn "TEMPLATE:"` and resolve every marker — fill it in or delete it.
3. Prune what the project doesn't have: no `js/` → drop the `js` tree and the
   JavaScript section of `AGENTS.md`; no DB → drop the migration bullets.
4. Add project-specific situational guides to `agents/` as they emerge
   (dev environment, deploying, browser tooling, …) and index them in
   `AGENTS.md` — one line per guide naming its trigger.

Two conventions the skeleton bakes in that are choices, not laws: `snafu` in
libraries + `eyre` at binary edges for errors, and the
[`termicy`](https://docs.rs/termicy) cancellation convention for shutdown.
Keep or replace deliberately.
