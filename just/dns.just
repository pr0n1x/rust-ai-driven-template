# DNS binding for the active compose context's `.test` zone (RFC 6761 —
# `.local` belongs to mDNS). It adapts to the context selected by direnv
# via COMPOSE_CONTEXT, the same variable that picks the compose file. Only
# the zone is a constant: the resolver's address and its bridge subnet are
# read off the running dns container, because every context pins them in
# its *local* tier (stack/examples/compose[.<ctx>].local.yml) — a checkout
# without one has no CoreDNS at any fixed address.
#
# Zone layout (see stack/dns/Corefile*): every compose service sits under
# `<svc>.svc.<zone>`, and the hand-managed vhosts resolve to the caddy
# reverse proxy.

# The zone follows the context: the default stack serves `<name>.test`,
# a `beta` context `beta.test`.
dns_domain := compose_context + ".test"
# The Windows-reachable resolver address: CoreDNS's pinned bridge address,
# as the local tier example sets it. Windows can't ask the docker daemon,
# so the NRPT scripts get it as a literal.
# TEMPLATE: turn this into an if-chain on `compose_context` when more
# contexts pin their own resolvers.
dns_win_addr := "172.30.0.53"
# The names stack/dns/Corefile* resolves by hand, checked by `dns-status`.
# TEMPLATE: keep in step with the exact rewrites in the Corefiles.
dns_hand_managed := ""

[private]
_dns-running:
    @if [ -z "$({{compose}} ps --status running -q dns 2>/dev/null)" ]; then \
        echo "compose dns service is not running — start the stack with 'just up'"; \
        exit 1; \
    fi

# The running resolver's address and the subnet of the bridge it sits on, as
# "<ip> <subnet>". Requires the dns service to be up (see _dns-running).
[private]
_dns-addr:
    @cid=$({{compose}} ps --status running -q dns 2>/dev/null | head -1); \
        if [ -z "$cid" ]; then echo "dns service is not running" >&2; exit 1; fi; \
        ip=$(docker inspect -f '{{{{range .NetworkSettings.Networks}}{{{{.IPAddress}}{{{{end}}' "$cid"); \
        net=$(docker inspect -f '{{{{range $name, $_ := .NetworkSettings.Networks}}{{{{$name}}{{{{end}}' "$cid"); \
        subnet=$(docker network inspect -f '{{{{(index .IPAM.Config 0).Subnet}}' "$net"); \
        echo "$ip $subnet"

# These dns related recipes run on Linux *and* WSL2 (just classifies both as
# "linux"). They bind the resolver of the host they run on — fine on native
# Linux, but inside WSL2 that only affects the distro, not Windows. WSL2 is
# detected via /proc/sys/kernel/osrelease (carries "WSL"/"microsoft"); the
# hint points at the *-win targets that configure the Windows host.
[private]
_warn-if-wsl:
    @if grep -qiE 'microsoft|wsl' /proc/sys/kernel/osrelease 2>/dev/null; then \
        echo "note: running under WSL2 — this binds the distro's resolver only."; \
        echo "      to resolve *.{{dns_domain}} from Windows, use the bind-win / unbind-win targets."; \
        echo; \
    fi

# Route the active context's `.test` zone through its compose CoreDNS on the Linux host (sudo).
[linux]
bind: _warn-if-wsl _dns-running
    @set -- $(just _dns-addr); dns_ip="$1"; dns_net="$2"; \
        iface=$(ip -o -4 route show "$dns_net" 2>/dev/null | awk '!/linkdown/ {print $3}'); \
        if [ -z "$iface" ]; then echo "compose bridge not found; is the stack up?"; exit 1; fi; \
        echo "Routing {{dns_domain}} -> $dns_ip via $iface"; \
        sudo resolvectl dns "$iface" "$dns_ip"; \
        sudo resolvectl domain "$iface" '~{{dns_domain}}'; \
        resolvectl status "$iface" | grep -E 'DNS|Domain'

# Print the interface(s) whose resolvectl config routes this context's zone.
# Matched by routing domain alone — the resolver's address is only knowable
# while the stack is up. Reads systemd-resolved,
# NOT the live bridge route, so it still finds a binding after the stack is
# down (route-based discovery can't — the bridge/route is gone, yet resolvectl
# may still hold the rule).
[private]
_dns-bound-ifaces:
    @resolvectl domain 2>/dev/null \
        | awk -v dom='~{{dns_domain}}' \
            '/^Link/ && index($0, dom) { gsub(/[():]/, "", $3); print $3 }' \
        | sort -u

# Finds the interface via systemd-resolved, so it still reverts a stale
# binding when the stack is already down.
#
# Revert any resolvectl binding for this context's `.test` zone (sudo).
[linux]
unbind: _warn-if-wsl
    @ifaces=$(just _dns-bound-ifaces); \
        if [ -z "$ifaces" ]; then \
            echo "no {{dns_domain}} binding in resolvectl; nothing to revert"; \
            exit 0; \
        fi; \
        for iface in $ifaces; do \
            echo "Reverting DNS / domain bindings on $iface"; \
            sudo resolvectl revert "$iface"; \
        done

# Read from systemd-resolved, so a stale binding still shows with the stack
# down; the resolution checks run only when the dns service is up, and cover
# both the automatic `svc` branch and the hand-managed names.
#
# Show the resolvectl binding for this context's `.test` zone and what answers under it.
[linux]
dns-status: _warn-if-wsl
    @ifaces=$(just _dns-bound-ifaces); \
        if [ -z "$ifaces" ]; then \
            echo "no {{dns_domain}} binding in resolvectl (run \`just bind\`)"; \
        else \
            for iface in $ifaces; do \
                echo "bound on $iface:"; \
                resolvectl status "$iface" | grep -E 'DNS Servers|DNS Domain'; \
            done; \
        fi
    @echo
    @if [ -n "$({{compose}} ps --status running -q dns 2>/dev/null)" ]; then \
            echo "resolve check:"; \
            for svc in $({{compose}} ps --services); do \
                getent hosts "$svc.svc.{{dns_domain}}" || { echo "  $svc.svc.{{dns_domain}} isn't resolvable from host"; break; }; \
            done; \
            for name in {{dns_hand_managed}}; do \
                getent hosts "$name.{{dns_domain}}" || echo "  $name.{{dns_domain}} isn't resolvable from host (caddy not up?)"; \
            done; \
        else \
            echo "resolve check skipped — compose dns service not running"; \
        fi

# ─── Windows / WSL2 DNS targets (UNTESTED) ────────────────────────────────
# The recipes below were authored against the documented Windows NRPT /
# PowerShell-interop behavior but have not been run on a real Windows host
# yet. Treat them as a starting point; verify before relying on them.

[private]
_wsl-precheck:
    @command -v powershell.exe >/dev/null 2>&1 || { \
        echo "powershell.exe not on PATH — *-win targets require WSL2 with Windows interop"; \
        exit 1; \
    }
    @command -v wslpath >/dev/null 2>&1 || { \
        echo "wslpath not found — *-win targets require WSL2"; \
        exit 1; \
    }

# Add an NRPT rule routing this context's `.test` zone to its CoreDNS on the Windows host (UAC prompt; from WSL2).
[linux]
bind-win: _wsl-precheck
    @script=$(wslpath -w {{justfile_directory()}}/stack/windows/dns-bind.ps1); \
        echo "Triggering elevated PowerShell (UAC will prompt)..."; \
        powershell.exe -NoProfile -Command "Start-Process powershell.exe -Wait -Verb RunAs -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '$script', '-Namespace', '.{{dns_domain}}', '-DnsServer', '{{dns_win_addr}}'"

# Remove this context's `.test` NRPT rule on the Windows host (UAC prompt; from WSL2).
[linux]
unbind-win: _wsl-precheck
    @script=$(wslpath -w {{justfile_directory()}}/stack/windows/dns-unbind.ps1); \
        echo "Triggering elevated PowerShell (UAC will prompt)..."; \
        powershell.exe -NoProfile -Command "Start-Process powershell.exe -Wait -Verb RunAs -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '$script', '-Namespace', '.{{dns_domain}}'"

# Show this context's `.test` NRPT rules on the Windows host (no admin; from WSL2).
[linux]
dns-status-win: _wsl-precheck
    @script=$(wslpath -w {{justfile_directory()}}/stack/windows/dns-status.ps1); \
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$script" -Namespace '.{{dns_domain}}'

# Native Windows variants of the same operations.
[windows]
bind:
    powershell.exe -NoProfile -Command "Start-Process powershell.exe -Wait -Verb RunAs -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '{{justfile_directory()}}\stack\windows\dns-bind.ps1', '-Namespace', '.{{dns_domain}}', '-DnsServer', '{{dns_win_addr}}'"

[windows]
unbind:
    powershell.exe -NoProfile -Command "Start-Process powershell.exe -Wait -Verb RunAs -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '{{justfile_directory()}}\stack\windows\dns-unbind.ps1', '-Namespace', '.{{dns_domain}}'"

[windows]
dns-status:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "{{justfile_directory()}}\stack\windows\dns-status.ps1" -Namespace '.{{dns_domain}}'
