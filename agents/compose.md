# Dev environment (docker compose)

- **Always drive compose through `stack/compose`**, never raw `docker
  compose` or `direnv exec .`. The wrapper evals
  `stack/context/export-env.sh`, which resolves the compose files, env
  file, profiles and project name for a *context*, so a bare `docker
  compose` silently acts on a different stack.
  - `--cx`/`--ctx`/`--context <name>` selects the context without direnv
    (`--cx <ctx>`); `--no-override` skips the declared override files;
    `--env` (or `--export`) prints what the invocation resolves to — the
    resolver's `export`/`unset` lines, `eval`-able — and runs nothing.
  - `stack/context/` is the [stacx](https://github.com/pr0n1x/stacx) git
    submodule `stack/compose` links into: `git submodule update --init`
    after a fresh clone or in a new worktree.
  - `source stack/context/completion.bash` for context/subcommand/service
    completion.
- **Compose files are tiered**, merged left to right (last wins):
  `compose.<ctx>.yml` → `.local.yml` → `$COMPOSE_CTX_OVERRIDES` →
  `.override.yml`. The local and override files are gitignored and
  personal; keep a tracked `*.dist.yml` to copy from
  (`compose.local.dist.yml`).
- **Never put single-instance config in a base compose file** — fixed
  `container_name`, a pinned subnet, a DNS server's address. It is global to
  the docker daemon, so it stops a second checkout (a worktree) from running
  the same stack. That config is this machine's identity for the stack, so
  it belongs in the **local tier**; the override tier above it is for what
  must win — swapped images, a `!reset` service. A parallel instance runs
  with `stack/compose --no-override --cx <ctx> up -d`, which skips both.
  Consequently **resolve containers by compose label, not by name** —
  through the wrapper (`stack/compose --cx <ctx> ps -q <service>`) or with
  a raw `docker ps --filter label=com.docker.compose.project=… --filter
  label=com.docker.compose.service=…`.
- **`compose.<ctx>.env` is per-machine** and gitignored: this
  checkout has one, the server has its own, and their values legitimately
  differ (subnets, credentials, the image-version variable). Deploying
  means shipping the compose files; edit each host's env file in place —
  copying one machine's over another's silently replaces that host's
  configuration.
- **HTTPS on the local zones**: `just cert-root` creates the dev CA in
  `workdir/ssl/local/` (gitignored — recipes in the repo, never keys) and
  `just cert <zone>.test` issues a wildcard certificate for a zone. Trust
  is per store: `just cert-trust` serves the system bundle (curl, openssl),
  `just cert-trust-nss` serves NSS — Chrome/Chromium, Firefox and
  Playwright read NSS, never the system bundle.
<!-- TEMPLATE: add the project's real-data helpers here (DB/metrics
     backup-restore scripts), so agents know the sanctioned way to fill a
     local stack. -->

## Building and deploying

<!-- TEMPLATE: this section assumes the common shape — images tagged by a
     `<PROJECT>_VERSION` env variable, a registry the server pulls from, the
     checkout's own env file pinning `<PROJECT>_VERSION=local`. Adjust names
     and add the project's release recipe. -->

- **The server normally runs `latest`**, so the usual release is: build and
  push `latest`, then `up -d --pull=always` on the server. Numbered tags
  (`v0.2.0`, …) are rare — reserved for when a deploy needs precision, such
  as a staged migration cutover that must land one version before another,
  or an anchor to roll back to.
- **Always pass the version explicitly when building**, and skip the
  discovered tiers:

      <PROJECT>_VERSION=latest stack/compose --ctx <ctx> \
          --no-override --profile all build --push

  Both parts matter. The checkout's env file pins
  `<PROJECT>_VERSION=local` — the tag its own images carry — so an implicit
  build tags a release `:local` and pushes that; a shell variable outranks
  the env file, which is what makes the prefix work. And `--no-override`
  keeps the personal tiers out: the local tier can swap in dev-only
  dockerfiles and rename the images, building something other than what
  the tag claims.
- Builds run against **the current working tree**. To build an older tag,
  check it out in a worktree and build there — a worktree has its own env
  file or, more often, none, so the version there falls back to the
  compose default. Passing it explicitly is what makes the tag independent
  of the directory the build runs in.
- **Deploying**: ship any changed compose/provisioning files, set the
  version in *that host's* env file if it isn't `latest`, then `stop` the
  app services before `up -d --pull=always` — so no old binary is running
  while migrations alter the schema.
