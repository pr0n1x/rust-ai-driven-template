# Dev runtime

<!-- TEMPLATE: adjust the service examples to the project's real services. -->

The shared local plumbing under `stack/` and `just/`: a **multi-target Rust
build pipeline**, a **context-keyed compose workflow**, and the **name + TLS
layer** (CoreDNS, Caddy, a local CA) that makes the stack reachable from the
host as `https://<vhost>.projname.test/` rather than a port number. Together they
let any binary in the workspace ship as a production image, and let several
stack contexts (and several checkouts of the same context) run side by side
without colliding.

## Build pipeline

Three Dockerfiles share the same multi-stage pattern: `builder-base` → `builder`
→ `runtime`. The binary to compile is selected by `ARG EXECUTABLE_NAME` (with
optional `ADDITIONAL_EXECUTABLES`), so one file builds any crate in the
workspace.

| File | Output | Use for |
|---|---|---|
| `alpine.dockerfile` | static-musl binary in Alpine | smallest image with shell + utilities |
| `gnu.dockerfile` | dynamic-glibc binary in Debian-slim | C deps that prefer glibc |
| `scratch.dockerfile` | fully static binary in `scratch` + busybox | minimal production image |

Two more Dockerfiles support the **dev loop**, skipping the in-container build
entirely:

| File | What it is |
|---|---|
| `gnu-runtime.dockerfile` | just the Debian-slim runtime stage (no builder) — a base for prebuilt binaries |
| `gnu-prebuilt.dockerfile` | the same runtime stage with the entrypoint wired to `EXECUTABLE_NAME`; the binary itself is **bind-mounted from `./target/debug/`** by the compose service |

The dev-loop pattern: `cargo build` on the host, then the compose service
runs the host-built debug binary inside the glibc runtime image — the
commented `server` block in `stack/examples/compose.local.yml` shows the swap,
and the `_docker-prebuild` helper in `just/compose.just` builds the binary
first whenever the swap is active. It trades image purity for iteration speed and is dev-only —
production images come from the three builder Dockerfiles above. (The host
binary must be glibc-compatible with Debian trixie; building on a
significantly newer distro can fail at runtime.)

`docker-entrypoint.sh` is a classic ENTRYPOINT shim: a leading `-` flag, `help`,
or an unknown command is forwarded to `/app/${EXECUTABLE_NAME}`; anything else
(e.g. `sh`) runs directly.

## Compose contexts

A **context** is a name — `projname` (the default) or a second stack, `beta`
say — that selects a compose file, an env file, a profile and a project name in one move.
`stack/context/export-env.sh` — the context resolver — computes it;
everything else drives that script. It lives in `stack/context/`, the
[stacx](https://github.com/pr0n1x/stacx) git submodule that `stack/compose`
links into — `git submodule update --init` after a fresh clone or in a new
worktree.

**Always go through `stack/compose`**, never a bare `docker compose`. The
wrapper evals the context resolver itself and forwards every remaining
argument, so the same namespacing applies in a script, in CI, or in any shell
where `.envrc` was never loaded:

```sh
stack/compose --cx beta up -d
stack/compose --cx beta ps
stack/compose logs -f caddy      # COMPOSE_CONTEXT taken from the environment
```

| Flag | Effect |
|---|---|
| `--cx` / `--ctx` / `--context <name>` | select the context without direnv (`=<name>` also works) |
| `--no-override` | clear `COMPOSE_CTX_OVERRIDES` — run the base stack alone |
| `--env` / `--export` | print what the invocation resolves to — the resolver's `export`/`unset` lines, `eval`-able — and run nothing |

`source stack/context/completion.bash` from your shell rc adds context /
subcommand / service completion and the `dok` shorthand.

For an interactive shell, copy or symlink `.envrc.example` to `.envrc` and run
`direnv allow`: it sources `stack/context/envrc`, which evals the context
resolver.

direnv is optional, though: gitignored `context[.<ctx>].env` files carry
the same configuration for shells without it. A `COMPOSE_CONTEXT=` line in
`context.env` pins the context, and the `COMPOSE_CTX_*` knobs live in
either file (only those keys are read; values are literal, never
evaluated). When a context-specific `context.<ctx>.env` exists, it is read
first and `context.env` fills the knobs it left unset. All of it is read
only where the environment is silent, so `--cx`, `--no-override` and any
exported variable still win, and edits take effect immediately — nothing
from the files is re-exported into the calling shell.

### What a context resolves to

- a context-namespaced `COMPOSE_PROJECT_NAME` (`<dir>-<ctx>`), so containers,
  volumes and networks don't collide;
- `compose.<ctx>.ya?ml` as the base file (a legacy `docker-compose.<ctx>.ya?ml`
  spelling takes precedence when present);
- the env file paired to the base file's stem — `compose.<ctx>.env`
  or `docker-compose.<ctx>.env` — if present;
- the context name as a compose profile.

A context with **no compose file of its own** is just another name for the
default stack: the context resolver drops it and takes the default path,
warning on stderr unless the name is the default stack's own. The name
`default` is reserved as the explicit spelling for the default stack:
`--cx default` selects it even where a `COMPOSE_CONTEXT=` pin in
`context.env` would otherwise choose — or where base = context, a
`compose.<base>.yml` having turned the stack's own name into a real
context of its own. `$COMPOSE_CTX_FORCE_FILES`, `$COMPOSE_CTX_PROFILES` and
`$COMPOSE_CTX_ENV_FILES` are per-shell escape hatches on top.

### The file tiers

Compose files are merged **left to right, last wins**:

    <stem>.<ctx>.ya?ml → $COMPOSE_CTX_OVERRIDES (colon-separated, in order)

The tiers are declared, never discovered: `COMPOSE_CTX_OVERRIDES` names
every extra tier as an **extensionless stem**, typically one line in
`context[.<ctx>].env` — `%compose.%context.local` — where `%compose`
stands for the base file's stem (`docker-compose` or `compose`) and
`%context` for the context name (`.%context` drops its dot for the
default context). Each stem is probed for what exists: `<stem>.ya?ml`
joins `COMPOSE_FILE`, and `<stem>.env` joins `COMPOSE_ENV_FILES` — so a
tier can carry compose config, redeclared variables
(`IMAGE_TAG=…`; a later env file wins), or both. An entry spelling
a known extension names that one file literally. A tier matching nothing
on disk is skipped with a stderr note — contexts without a tier are
normal under a generic declaration, and a typo still shows itself. The
tier files are gitignored and personal; each has a tracked example under
`stack/examples/` to copy from. `--no-override` clears the variable
(set-but-empty beats the context env files, which fill only unset ones),
and `$COMPOSE_CTX_ENV_FILES` stays the strongest env layer.

An override file's name can collide with a context's: `compose.local.yml`
also reads as `compose.<ctx>.yml` for a context named `local`, so `--cx
local` would resolve the override file as that context's *base* file — a
near-empty stack under the project `<base>-local`, with `compose.local.env`
as its env file. The context resolver rejects `local` and `override` as
context names outright (a stderr note, then the default path); it knows only
those two words, so never give an override file and a context the same name.

- **Base file** — everything that is true of the stack anywhere. It must carry
  **no single-instance config**: no fixed `container_name`, no pinned subnet, no
  DNS server address. Those are global to the docker daemon, so baking them in
  stops a second checkout from running the same stack.
- **Local tier** — this machine's identity for the stack: the container names,
  the pinned bridge, the CoreDNS address, published ports. Loaded first, so the
  tiers above can still overrule it.
- **Override tier** — what must win: a swapped image, a `!reset` service.

A parallel instance (a worktree beside the main checkout) therefore runs with
`stack/compose --no-override --cx <ctx> up -d`. Because container names come
from a tier that may be absent, **resolve containers by compose label, not by
name** — `--filter label=com.docker.compose.project=…` plus
`--filter label=com.docker.compose.service=…`.

`compose.<ctx>.env` is **per-machine** and gitignored: this checkout has
one, the server has its own, and their values legitimately differ (subnets,
credentials, image tag). Deploying ships the compose files; each host's env file
is edited in place.

## Local domains

Each context serves its own zone from a CoreDNS sidecar — `projname.test` for the
default context, `beta.test` for a `beta` context. `.test` is the TLD reserved
for exactly this (RFC 6761); `.local` belongs to mDNS.

| Name | Resolves to |
|---|---|
| `<vhost>.projname.test` | the caddy reverse proxy (one per hand-managed vhost) |
| `<service>.svc.projname.test` | that compose service's container |

The zone is a **rewrite table, not a set of records**: nothing in
`stack/dns/Corefile` pins an address. Docker's embedded resolver on
`127.0.0.11` already knows every service by its bare label, so each query is
rewritten to one and `answer auto` restores the original FQDN. The
hand-managed third-level names are exact rewrites placed **ahead** of the
automatic `svc` suffix rewrite:

    rewrite name exact api.projname.test. caddy. answer auto
    rewrite name suffix .svc.projname.test. . answer auto

Adding a service costs nothing: it is reachable at `<svc>.svc.projname.test` the
moment it exists. A name is hand-managed only when it must point somewhere
other than its own container — a vhost behind caddy — or when it is the target
of host-run tooling under a short name, as a database's `postgres.projname.test`
would be. A second `.` server block serves
`/etc/hosts` with fallthrough, then the embedded resolver, then `8.8.8.8`, for
containers that point at this sidecar for general DNS.

Containers opt in with `dns: [<coredns>]` and `dns_search: [svc.projname.test]`
(the `x-dns` anchor), so an unqualified service name still resolves to that
service while the vhost names reach caddy.

The sidecar wants a fixed address on a pinned bridge, both daemon-global, so
the whole thing — `dns` service, subnet, anchor — lives in the local tier:
`stack/examples/compose.local.yml` (CoreDNS at `172.30.0.53` on
`172.30.0.0/16`; a second context gets its own twin on another subnet). The
stack is fully functional without any of it — docker's own resolver already gives containers
each other's names. What the sidecar adds is **host-side** resolution.

Host-run binaries use the same zone and derive their URLs from the context in
`.envrc` (`.envrc.example` shows the shape).

### Binding the zone on the host

`just/dns.just` points the host resolver at the sidecar. `dns_domain` follows
`COMPOSE_CONTEXT` (`<ctx>.test`); the resolver's address and its bridge subnet
are read off the running `dns` container rather than hard-coded, so a checkout
without the local tier is simply told to start the stack.

| Recipe | Effect |
|---|---|
| `just bind` | `resolvectl dns <iface> <coredns>` + `resolvectl domain <iface> ~<zone>` (sudo) |
| `just unbind` | reverts every interface systemd-resolved shows for the zone — found through resolved, so it still works with the stack down |
| `just dns-status` | prints the binding, then resolves every `<svc>.svc.<zone>` plus the hand-managed names |
| `just bind-win` / `unbind-win` / `dns-status-win` | drive the Windows NRPT scripts in `stack/windows/*.ps1` from WSL2 via elevated PowerShell |

Under WSL2 the Linux recipes warn that they bind the distro's resolver only.
`dns_win_addr` carries the CoreDNS address as a literal (`172.30.0.53`),
because Windows cannot ask the docker daemon.

## Reverse proxy

A `caddy` service (`image: caddy:2`) is defined in `compose.yml`. It mounts
`stack/caddy/Caddyfile` at `/etc/caddy/Caddyfile:ro` and
`./workdir/ssl:/ssl:ro`. The shipped Caddyfile is an empty skeleton — the
project adds a vhost per HTTP service, each with a matching exact rewrite in
`stack/dns/Corefile`.

Name each upstream once as a snippet and import it per vhost, so two domains
for one service cannot drift apart:

    (api) { reverse_proxy api:8080 }

    api.projname.test {
        tls /ssl/local/app.test.crt /ssl/local/app.test.key
        import api
    }

**Caddy publishes no ports.** Where the zone is bound the names resolve
straight to the container, so 80/443 answer on its own address. A host that
must serve the outside world uncomments the `80:80` / `443:443` publication in
its local tier — also the only tier where claiming the machine's ports is
safe, one stack per host.

**Certificates must exist before caddy starts** — it refuses a vhost whose cert
files are missing and crash-loops until one exists ([Local TLS](#local-tls)).

**Editing a Caddyfile needs the container recreated, not reloaded.** It is
bind-mounted as a single file, so an editor that writes a replacement (rather
than truncating in place) leaves the running container on the old inode: the
reload reports success, caddy logs `config is unchanged`, and the old
certificate keeps being served. `stack/compose up -d --force-recreate caddy`
— plain `up -d` is not enough either, since the service definition itself has
not changed. A renewal, where only the certificate files change, is the case a
reload does handle.

## Local TLS

`just/cert.just` is a local CA: in-repo, non-interactive, no `mkcert`.
Everything lands in `workdir/ssl/local/`, which is gitignored — the repo
carries the recipes, never a key or a certificate, so every host issues its
own.

| Recipe | Effect |
|---|---|
| `just cert-root` | create `workdir/ssl/local/rootCA.{pem,key}` if absent (EC P-256, 3650 days); a no-op once one exists, so it is safe as a dependency |
| `just cert-root force` | re-sign the existing key with today's name constraints (the key is never replaced — delete `rootCA.key` by hand for that) |
| `just cert <domain>` | issue `workdir/ssl/local/<domain>.{crt,key}`, 825 days, `subjectAltName=DNS:<domain>,DNS:*.<domain>` |
| `just cert-trust` | install the root into the system store (`/usr/local/share/ca-certificates` + `update-ca-certificates`, sudo) — curl, openssl, docker builds |
| `just cert-trust-nss` | install it into `~/.pki/nssdb` and every Firefox profile via `certutil` — Chrome, Chromium, Firefox, Playwright |

One-time setup, then one certificate per zone:

    just cert-root
    just cert-trust
    just cert-trust-nss
    just cert projname.test

**The wildcard SAN is the point.** One certificate per context zone covers every
third-level name caddy serves, so adding a vhost needs no new certificate.

**The root is name-constrained.** It carries critical X.509 `nameConstraints`
permitting only `test` / `.test` (the `cert_name_constraints` variable; both
the bare and leading-dot spellings, because verifiers differ) — a key that
escapes the dev machine still cannot forge certificates for the rest of the
internet. Add a public subtree there when a locally-signed fallback for a real
domain is wanted, keeping the parent domain out. Since `cert-root` is a no-op
once a CA exists, widening the variable does not reach a CA already on disk:
`just cert` preflights the domain against the CA's *actual* constraints and,
on a mismatch, names the permitted subtrees and points at `just cert-root
force`.

The two trust stores are separate and both are needed: the system bundle serves
curl, openssl and docker builds; NSS serves browsers and Playwright. Both
recipes file the CA under one nickname (from the `cert_ca_label` variable) and
delete the old entry first, so re-installing a reissued root replaces it
instead of piling up. The 825-day leaf validity stays under Apple's cap for
locally-trusted certificates.

## Justfile layout

The root `justfile` holds only aliases and imports; recipes live one file per
concern:

| File | Contents |
|---|---|
| `just/rust.just` | `check`, `lint` (nightly fmt + clippy + machete), `fmt`, `test`, `clean` |
| `just/git.just` | `git-hooks`, `task-worktree`, `main-ff` — the plumbing of [agents/task-workflow.md](../agents/task-workflow.md) |
| `just/spec.just` | `spec-check`, and `decisions` / `decision` for reading a decision log by entry |
| `just/api.just` | `api-lint` over the interface definitions under `api/` |
| `just/compose.just` | the `compose` wrapper variable, the active-context variable, the `dc-*` recipes, `release`, the host-prebuild helper |
| `just/dns.just` | `bind` / `unbind` / `dns-status` and their Windows and WSL variants |
| `just/cert.just` | the local CA and per-domain issuance |

`import` merges everything into one namespace, so the files use each other's
variables and recipes freely — the dns recipes drive `compose.just`'s `compose`
wrapper.

Aliases: `h` help, `c` check, `f` fmt, `l` lint, `t` test, `p`/`pr` prepare,
`ctx`/`context` dc-context, `up`/`down`/`wipe`. The public `dc-*` recipes take
no arguments so they stay chainable — `just up bind` runs two of them.

`just prepare` (`just p`) chains `check`, `lint`, `test`, `spec-check` and
`api-lint`; it is what every commit must pass, and it needs no running stack.

## Windows

> **Untested.** This section and the `stack/windows/` scripts / `dns-*-win`
> targets were authored against the documented Windows behavior but have not
> been run on a real Windows host. Verify before relying on them.

The Linux `just bind` talks to `resolvectl` against the docker bridge — neither
exists natively on Windows. The Windows equivalent is an NRPT rule (the
`resolvectl domain` analog); `just bind-win` / `unbind-win` / `dns-status-win`
wrap the scripts in `stack/windows/` and drive them through elevated PowerShell
(UAC prompt). On a native-Windows `just`, the same `bind` / `unbind` /
`dns-status` names resolve to the Windows variants. Two setups keep the per-IP,
no-port-collision experience.

### WSL2 mirrored networking (Win 11 22H2+, WSL2 2.0+)

The cleanest path. Set `networkingMode=mirrored` in `%UserProfile%\.wslconfig`:

```ini
[wsl2]
networkingMode=mirrored
dnsTunneling=true
```

then `wsl --shutdown`. The Windows host now shares WSL2's network namespace —
the docker subnet is reachable from Windows directly. Inside the WSL2 distro,
`stack/compose up -d` brings the stack up; then `just bind-win` adds the
Windows NRPT rule.

**This is enough for both Windows *and* the WSL2 shell.** With
`dnsTunneling=true` (default under mirrored networking), WSL2 forwards its DNS
queries through the Windows resolution path, which applies the NRPT rule. So
after `bind-win`, `<vhost>.projname.test` resolves from Windows browsers/IDEs
*and* from inside the distro — no `resolvectl`, no `systemd-resolved`, no
`just bind`. No `ports:` mappings needed.

Without DNS tunneling (classic NAT networking), the NRPT rule covers Windows
only. To resolve the FQDNs *inside* a NAT-mode distro you'd instead run the
Linux-side `just bind`, which needs `systemd-resolved` running and
`generateResolvConf=false` in `/etc/wsl.conf` so the distro's
`/etc/resolv.conf` points at the resolved stub rather than being
auto-overwritten by WSL.

### Everything-inside-WSL2 (older Windows or WSL2)

Use WSL2 as your dev environment end-to-end — terminal, browser (via WSLg), IDE
(VS Code Remote-WSL or JetBrains WSL2 mode). Everything works as on Linux
because it *is* Linux; Windows is just the host OS.
