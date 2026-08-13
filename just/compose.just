# Compose plumbing: the wrapper, the active-context variable and the dc-*
# recipes.

# Every compose call goes through the wrapper: it resolves the context's
# compose files, env file, profiles and project name (docker/compose --env
# shows what), so a recipe can't act on the wrong stack or depend on direnv.
compose := justfile_directory() / "docker/compose"

# The active compose context (set by direnv or context.env via
# COMPOSE_CONTEXT, the same variable that selects the compose file). The
# default names the default stack: the wrapper resolves a context named
# like the base file's `name:` to the default stack itself.
# TEMPLATE: keep the fallback in sync with the `name:` in compose.yml.
compose_context := env_var_or_default("COMPOSE_CONTEXT", "app")

# The public recipes take no arguments, so they stay chainable — `just up
# <other-recipe>` runs two recipes, and an optional parameter would swallow
# the second as its context. The stack to act on is the private parameter,
# which a context-specific recipe passes explicitly instead of inheriting
# whatever the shell happens to point at.

# Start the stack.
dc-up: (_dc-up compose_context)

# Stop the stack, every profile of it.
dc-down: (_dc-down compose_context)

# Stop the stack and delete its volumes.
dc-wipe: (_dc-wipe compose_context)

# The compose variables come straight from the wrapper (`docker/compose
# --env`), so this can't drift from what the recipes actually run with.
# Show the active compose context and what it resolves to.
dc-context:
    @{{compose}} --env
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
