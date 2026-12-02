# Local development CA and per-domain certificates, in-repo and
# non-interactive. Everything lands in workdir/ssl/local/, which is
# gitignored — the repo carries these recipes, never a key or certificate.
# A TLS-terminating proxy (caddy, nginx) bind-mounts the directory
# read-only and serves the files.
#
# One-time setup for the `.test` zones:
#
#     just cert-root          # then install workdir/ssl/local/rootCA.pem (below)
#     just cert projname.test

ssl_dir := justfile_directory() / "workdir/ssl/local"

# TEMPLATE: the CA's display name — lands in the certificate subject, the
# trust-store nickname and the system-store filename below.
cert_ca_label := "projname dev"

# What this CA is allowed to sign, as X.509 nameConstraints. The `.test`
# TLD (RFC 6761) only; add a public subtree here when a locally-signed
# fallback for a real domain is wanted — and keep the parent domain out:
# the constraint is what keeps a leaked dev key from forging the rest of
# the domain. Both spellings of each subtree are listed — RFC 5280 treats
# `DNS:test` as the zone and everything under it, while some verifiers
# only honour the leading-dot form for subdomains.
cert_name_constraints := "permitted;DNS:test,permitted;DNS:.test"

# Root validity: long — re-installing a dev CA into every OS/browser trust
# store is the expensive part, so it should not expire often.
cert_root_days := "3650"
# Leaf validity: under Apple's 825-day cap on locally-trusted certificates,
# so the same recipe serves macOS clients too.
cert_days := "825"

# A no-op once one exists, so it is safe as a dependency. `force` re-signs the
# certificate from the same key, which is how a change to
# `cert_name_constraints` reaches a CA already on disk: leaves keep chaining to
# it, but trust stores pin the certificate, so the new one must be installed
# again everywhere the old one is. The key is never replaced — that would
# invalidate every certificate ever issued from it; delete rootCA.key by hand
# for that.
#
# Create the dev root CA (workdir/ssl/local/rootCA.{pem,key}) if absent; `force` re-signs it.
cert-root force="":
    #!/usr/bin/env bash
    set -euo pipefail
    case '{{force}}' in
    "" | force) ;;
    *) echo "unknown argument '{{force}}' — expected nothing or \`force\`" >&2; exit 1 ;;
    esac
    mkdir -p '{{ssl_dir}}'
    # Branch on the *key*, not the certificate: a key with no certificate is
    # the same job as a re-sign, and must never take the create path, which
    # would overwrite the key.
    if [ -f '{{ssl_dir}}/rootCA.key' ]; then
        if [ -f '{{ssl_dir}}/rootCA.pem' ] && [ -z '{{force}}' ]; then
            echo "root CA already exists in {{ssl_dir}} — \`just cert-root force\` re-signs it with today's nameConstraints"
            exit 0
        fi
        key=(-key '{{ssl_dir}}/rootCA.key')
        what="Re-signed"
    else
        key=(-newkey ec -pkeyopt ec_paramgen_curve:P-256 -keyout '{{ssl_dir}}/rootCA.key')
        what="Created"
    fi
    # nameConstraints hard-limits what this CA may sign (see
    # `cert_name_constraints`), so a key that escapes the dev machine still
    # cannot forge certificates for the rest of the internet.
    openssl req -x509 -new -noenc "${key[@]}" \
        -out '{{ssl_dir}}/rootCA.pem' \
        -days {{cert_root_days}} \
        -subj "/O={{cert_ca_label}}/CN={{cert_ca_label}} CA" \
        -addext "basicConstraints=critical,CA:TRUE" \
        -addext "keyUsage=critical,keyCertSign,cRLSign" \
        -addext "nameConstraints=critical,{{cert_name_constraints}}"
    chmod 600 '{{ssl_dir}}/rootCA.key'
    echo
    openssl x509 -in '{{ssl_dir}}/rootCA.pem' -noout -text \
        | sed -n '/Name Constraints/,/^ *[A-Z]/p' | head -8
    echo "$what {{ssl_dir}}/rootCA.pem — install it in both stores:"
    echo "  just cert-trust      # system (curl, openssl, docker builds)"
    echo "  just cert-trust-nss  # NSS: Chrome/Chromium, Firefox, agent-browser"
    if [ "$what" = Re-signed ]; then
        echo "Re-signing changes the issuer name, so every leaf signed by the old root"
        echo "no longer chains to it — reissue each one: just cert <name>"
    fi

# The nickname both trust recipes file the CA under, so re-installing a
# reissued root replaces the old entry instead of piling a second one up.
cert_ca_nick := cert_ca_label + " CA"
# Debian/Ubuntu convention: drop a .crt into this directory and run
# update-ca-certificates, which links it into /etc/ssl/certs.
cert_system_dir := "/usr/local/share/ca-certificates"
cert_system_file := replace(cert_ca_label, " ", "-") + "-ca.crt"

# Serves curl, openssl and anything else reading the system bundle — NOT browsers, which keep their own store.
#
# Install the root CA into the system trust store (sudo).
cert-trust:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ ! -f '{{ssl_dir}}/rootCA.pem' ]; then
        echo "no {{ssl_dir}}/rootCA.pem — run \`just cert-root\` first" >&2
        exit 1
    fi
    target='{{cert_system_dir}}/{{cert_system_file}}'
    # Copying over the existing file is what makes a reissue land:
    # update-ca-certificates rebuilds the hash links from scratch.
    sudo install -m 644 '{{ssl_dir}}/rootCA.pem' "$target"
    sudo update-ca-certificates
    echo "Installed as $target"

# Chrome, Chromium, Firefox and Playwright read NSS, never the system bundle.
#
# Install the root CA into the user's NSS databases.
cert-trust-nss:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ ! -f '{{ssl_dir}}/rootCA.pem' ]; then
        echo "no {{ssl_dir}}/rootCA.pem — run \`just cert-root\` first" >&2
        exit 1
    fi
    if ! command -v certutil >/dev/null; then
        echo "certutil not found — install it: sudo apt install libnss3-tools" >&2
        exit 1
    fi
    # ~/.pki/nssdb is the shared Chromium/Chrome store (created if absent,
    # which is the usual state on a machine where no cert was ever added by
    # hand); each Firefox profile keeps its own cert9.db beside it. Where
    # the profiles live depends on how Firefox was installed: a distro
    # package uses ~/.mozilla, the snap and the flatpak keep their own
    # trees — a leftover ~/.mozilla from an older install is NOT the one
    # the running browser reads, so every tree is scanned.
    dbs=("$HOME/.pki/nssdb")
    mkdir -p "$HOME/.pki/nssdb"
    [ -f "$HOME/.pki/nssdb/cert9.db" ] || certutil -N --empty-password -d "sql:$HOME/.pki/nssdb"
    for db in "$HOME"/.mozilla/firefox/*/cert9.db \
              "$HOME"/snap/firefox/common/.mozilla/firefox/*/cert9.db \
              "$HOME"/.var/app/org.mozilla.firefox/.mozilla/firefox/*/cert9.db; do
        [ -f "$db" ] && dbs+=("$(dirname "$db")")
    done
    # certutil loads every PKCS#11 module a store lists in its pkcs11.txt.
    # OpenSC's module (a smartcard setup leaves it in Chrome's store and in
    # Firefox profiles) registers a desktop-notification application on the
    # D-Bus session bus as it loads, and that registration waits out the
    # bus's 25-second call timeout before giving up — twice per store here,
    # as the delete and the add are separate calls. Nothing below needs the
    # bus, so an unreachable address makes the registration fail at once
    # instead; the module still loads, it just sends no notifications.
    export DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent
    for db in "${dbs[@]}"; do
        echo "$db"
        # Delete first: certutil keys entries by nickname, so re-adding a
        # reissued root under the same one would otherwise fail or leave the
        # stale certificate in place. `C,,` = trusted to issue server certs.
        certutil -D -n '{{cert_ca_nick}}' -d "sql:$db" >/dev/null 2>&1 || true
        certutil -A -n '{{cert_ca_nick}}' -t 'C,,' -d "sql:$db" -i '{{ssl_dir}}/rootCA.pem'
        echo "Installed into sql:$db"
    done
    echo
    echo "Firefox reads its database at startup — restart it to pick this up."

# Issue workdir/ssl/local/DOMAIN.{crt,key} signed by the root CA, SAN DOMAIN + *.DOMAIN (e.g. `just cert projname.test`).
cert domain: cert-root
    #!/usr/bin/env bash
    set -euo pipefail
    crt='{{ssl_dir}}/{{domain}}.crt'
    key='{{ssl_dir}}/{{domain}}.key'
    if [ -f "$crt" ] && [ -f "$key" ] \
        && openssl verify -CAfile '{{ssl_dir}}/rootCA.pem' "$crt" >/dev/null 2>&1; then
        echo "{{domain}} certificate already exists and verifies against the root CA — delete $crt to re-issue"
        exit 0
    fi
    # Preflight the CA's own limits. `cert-root` is a no-op once a CA
    # exists, so widening `cert_name_constraints` does NOT reach a CA
    # already on disk — without this check the recipe would write a key and
    # a certificate and only then fail `openssl verify` with "permitted
    # subtree violation", which says nothing about the fix.
    permitted=$(openssl x509 -in '{{ssl_dir}}/rootCA.pem' -noout -text \
        | sed -n '/Name Constraints/,/^ *X509v3\|^ *Signature/p' \
        | grep -oE 'DNS:[^ ,]+' | cut -d: -f2- || true)
    if [ -n "$permitted" ]; then
        # A subtree permits its own name and anything under it, so
        # `projname.test` covers `api.projname.test`; the leading-dot spelling of
        # the same subtree is equivalent here.
        allowed=""
        for subtree in $permitted; do
            subtree="${subtree#.}"
            case "{{domain}}" in
            "$subtree" | *".$subtree") allowed=1 ;;
            esac
        done
        if [ -z "$allowed" ]; then
            echo "the root CA may not sign {{domain}}: its nameConstraints permit only $(echo $permitted | tr '\n' ' ')" >&2
            echo "add the subtree to \`cert_name_constraints\` in just/cert.just, then: just cert-root force" >&2
            exit 1
        fi
    fi
    # Scratch files stay inside the gitignored ssl dir; cleaned on exit.
    csr='{{ssl_dir}}/{{domain}}.csr'
    ext='{{ssl_dir}}/{{domain}}.ext'
    trap 'rm -f "$csr" "$ext"' EXIT
    openssl req -new -noenc \
        -newkey ec -pkeyopt ec_paramgen_curve:P-256 \
        -keyout "$key" -out "$csr" \
        -subj "/CN={{domain}}"
    # The wildcard SAN is the point: one cert per zone covers every
    # third-level name a proxy serves (grafana.{{domain}}, api.{{domain}}, ...).
    printf '%s\n' \
        "basicConstraints=critical,CA:FALSE" \
        "keyUsage=critical,digitalSignature" \
        "extendedKeyUsage=serverAuth" \
        "subjectAltName=DNS:{{domain}},DNS:*.{{domain}}" >"$ext"
    openssl x509 -req -in "$csr" \
        -CA '{{ssl_dir}}/rootCA.pem' -CAkey '{{ssl_dir}}/rootCA.key' -CAcreateserial \
        -days {{cert_days}} -extfile "$ext" -out "$crt"
    chmod 600 "$key"
    openssl verify -CAfile '{{ssl_dir}}/rootCA.pem' "$crt"
