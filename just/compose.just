# Compose plumbing: the wrapper, the active-context variable, the dc-*
# recipes and the host-prebuild helper.

# Every compose call goes through the wrapper: it resolves the context's
# compose files, env file, profiles and project name (stack/compose --env
# shows what), so a recipe can't act on the wrong stack or depend on direnv.
compose := justfile_directory() / "stack/compose"

# The active compose context (set by direnv or context.env via
# COMPOSE_CONTEXT, the same variable that selects the compose file). The
# default names the default stack: the wrapper resolves a context named
# like the base file's `name:` to the default stack itself.
# TEMPLATE: keep the fallback in sync with the `name:` in compose.yml.
compose_context := env_var_or_default("COMPOSE_CONTEXT", "projname")

# The public recipes take no arguments, so they stay chainable — `just up
# bind` runs two recipes, and an optional parameter would swallow the second
# as its context. The stack to act on is the private parameter, which a
# context-specific recipe passes explicitly instead of inheriting whatever
# the shell happens to point at.

# Start the stack.
# TEMPLATE: a service that may run a host-built binary gets a prebuild
# dependency here: (_docker-prebuild compose_context "<service>" "/app/<binary>").
dc-up: (_dc-up compose_context)

# Stop the stack, every profile of it.
dc-down: (_dc-down compose_context)

# Stop the stack and delete its volumes.
dc-wipe: (_dc-wipe compose_context)

# `--no-override` keeps the personal tiers out, so the host-binary
# dockerfile can't stand in for the real one, and the version is explicit
# because a checkout's env file may pin IMAGE_TAG=local.
# Build and push the registry images from this tree, tagged VERSION.
release version="latest":
    IMAGE_TAG={{version}} {{compose}} --cx default --no-override --profile all build --push

# Caddy reads certificate files once and does not watch them, so a renewed
# one only reaches clients after this. Defaults to the active context; name
# another to reach it from any shell.
#
# Reload a stack's caddy (e.g. `just dc-caddy-reload <ctx>`).
dc-caddy-reload ctx=compose_context:
    #!/usr/bin/env bash
    set -euo pipefail
    # By compose label, never by container name — only a local tier pins one.
    project=$(eval "$({{compose}} --cx '{{ctx}}' --export)"; printf '%s' "$COMPOSE_PROJECT_NAME")
    caddy=$(docker ps -q \
        --filter "label=com.docker.compose.project=$project" \
        --filter label=com.docker.compose.service=caddy | head -1)
    [ -n "$caddy" ] || { echo "no running caddy in {{ctx}} — nothing to reload" >&2; exit 1; }
    # A reload picks up new certificate FILES. A changed Caddyfile needs the
    # container recreated: it is bind-mounted as a single file, so an editor
    # that writes a replacement leaves this container on the old inode.
    docker exec "$caddy" caddy reload --config /etc/caddy/Caddyfile
    echo "caddy reloaded in {{ctx}}"

# The compose variables come straight from the wrapper (`stack/compose
# --env`), so this can't drift from what the recipes actually run with.
# Show the active compose context and what it resolves to.
dc-context:
    @{{compose}} --env
    @echo "dns zone        : {{dns_domain}} $(just _dns-addr 2>/dev/null | awk '{print "via "$1" on "$2}')"
    @echo "docker context  : $(docker context show 2>/dev/null)"

[private]
_dc-up context:
    {{compose}} --cx '{{context}}' up -d

[private]
_dc-down context:
    {{compose}} --cx '{{context}}' --profile all down

[private]
_dc-wipe context:
    @echo "Tearing down docker stack and removing volumes..."
    {{compose}} --cx '{{context}}' --profile all down -v --remove-orphans

# Prebuild a host-side binary for compose SERVICE, but ONLY when its image is the
# prebuilt variant (stack/gnu-prebuilt.dockerfile), which expects the binary
# built on the host and bind-mounted in. The self-building dockerfiles
# (gnu/scratch/alpine) compile their own binary, and a service absent from the
# resolved config or without a build section has no image to feed, so those
# are no-ops.
# BINPATH is the in-container mount target of the binary: its basename is the
# cargo --bin to build, and the ./target/<profile>/ source it maps to selects
# the debug/release profile.
# CONTEXT names the stack to resolve the service in, so a recipe can prebuild
# for a stack that is not the active one.
[private]
_docker-prebuild context service binpath:
    @command -v jq >/dev/null 2>&1 || { echo "jq is required to inspect the compose config"; exit 1; }
    @if ! cfg=$({{compose}} --cx {{context}} config {{service}} --format json 2>/dev/null); then \
            {{compose}} --cx {{context}} config -q || exit 1; \
            echo "{{service}} is not in the {{context}} compose config — no host prebuild needed"; \
            exit 0; \
        fi; \
        dockerfile=$(printf '%s' "$cfg" | jq -r '.services."{{service}}".build.dockerfile? // ""'); \
        case "$dockerfile" in \
            *gnu-prebuilt*) ;; \
            '') echo "{{service}} has no build config (image-only service) — no host prebuild needed"; exit 0;; \
            *) echo "{{service}} builds from '$dockerfile' (self-building image) — no host prebuild needed"; exit 0;; \
        esac; \
        src=$(printf '%s' "$cfg" | jq -r '.services."{{service}}".volumes[]? | select(.target == "{{binpath}}") | .source'); \
        case "$src" in \
            */target/release/*) flag=" --release"; profile="release";; \
            */target/debug/*)   flag="";           profile="debug";; \
            *) echo "cannot tell debug/release from the mounted path: '$src'"; exit 1;; \
        esac; \
        bin=$(basename "{{binpath}}"); \
        echo "gnu-prebuilt detected for {{service}} — building host binary $bin ($profile) to match the mount"; \
        cargo build$flag --bin "$bin"
