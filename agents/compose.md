# Dev environment (docker compose)

- **Always drive compose through `stack/compose`**, never raw `docker
  compose` or `direnv exec .`. The wrapper evals the context resolver
  (`stack/context/export-env.sh`), which resolves the compose files, env
  files, profiles and project name for a *context*, so a bare `docker
  compose` silently acts on a different stack.
  - `--cx`/`--ctx`/`--context <name>` selects the context without direnv
    (`--cx <ctx>`); `--no-override` clears the declared override tiers;
    `--env` (or `--export`) prints what the invocation resolves to — the
    resolver's `export`/`unset` lines, `eval`-able — and runs nothing.
  - `stack/context/` is the [stacx](https://github.com/pr0n1x/stacx) git
    submodule `stack/compose` links into: `git submodule update --init`
    after a fresh clone or in a new worktree. Its
    [README](../stack/context/README.md) is the reference for how a
    context resolves; [docs/dev-runtime.md](../docs/dev-runtime.md)
    covers how this project uses it. The `stacx` skill carries the same
    for an agent at work.
  - `source stack/context/completion.bash` for context/subcommand/service
    completion.
- **Compose files are tiered**, merged left to right (last wins): the
  context's base file, then the tiers `COMPOSE_CTX_OVERRIDES` declares in
  the gitignored `context[.<ctx>].env` — here `%compose.%context.local`,
  followed by `%compose.%context.override` when needed. Nothing is
  discovered: an undeclared tier file is inert. The tier files are
  gitignored and personal; each has a tracked `stack/examples/*.yml` to
  copy from.
- **Never put single-instance config in a base compose file** — fixed
  `container_name`, a pinned subnet, a DNS server's address. It is global to
  the docker daemon, so it stops a second checkout (a worktree) from running
  the same stack. That config is this machine's identity for the stack, so
  it belongs in the **local tier**; the override tier after it is for what
  must win — swapped images, a `!reset` service. A parallel instance runs
  with `stack/compose --no-override --cx <ctx> up -d`, which clears both.
  Consequently **resolve containers by compose label, not by name** —
  through the wrapper (`stack/compose --cx <ctx> ps -q <service>`) or with
  a raw `docker ps --filter label=com.docker.compose.project=… --filter
  label=com.docker.compose.service=…` (as `just dc-caddy-reload` does).
- **`compose.<ctx>.env` is per-machine** and gitignored: this
  checkout has one, the server has its own, and their values legitimately
  differ (subnets, credentials, `IMAGE_TAG`). Deploying
  means shipping the compose files; edit each host's env file in place —
  copying one machine's over another's silently replaces that host's
  configuration.

## Building and deploying

<!-- TEMPLATE: the release policy below is a default — `latest` on the
     server, numbered tags for precision. State the project's own. -->

- **The server normally runs `latest`**, so the usual release is: build and
  push `latest`, then `up -d --pull=always` on the server. Numbered tags
  (`v0.2.0`, …) are rare — reserved for when a deploy needs precision, such
  as a staged cutover that must land one version before another, or an
  anchor to roll back to.
- **Always pass the version explicitly when building**, and skip the
  declared tiers:

      just release            # or: just release 0.3.0
      # which runs:
      IMAGE_TAG=latest stack/compose --cx default \
          --no-override --profile all build --push

  Both parts matter. A checkout's env file may pin `IMAGE_TAG=local` — the
  tag its own images carry — so an implicit build tags a release `:local`
  and pushes that; a shell variable outranks the env file, which is what
  makes the prefix work. And `--no-override` keeps the personal tiers out:
  the local tier can swap in the host-binary dockerfile and rename the
  image (`:prebuilt-local`), building something other than what the tag
  claims.
- Builds run against **the current working tree**, usually `develop`. To
  build an older tag, check it out in a worktree and build there — a
  worktree has its own env file or, more often, none, so the version there
  falls back to the compose default. Passing it explicitly is what makes
  the tag independent of the directory the build runs in.
- **Deploying**: ship any changed compose/provisioning files, set the
  version in *that host's* env file if it isn't `latest`, then `up -d
  --pull=always`. Never deploy unasked.
