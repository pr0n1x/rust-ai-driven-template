# UNTESTED: authored against documented NRPT behavior, not yet run on a
# real Windows host. Verify before relying on it.
#
# Route *<Namespace> through the compose CoreDNS at <DnsServer> via NRPT.
# The defaults cover the default stack; the just recipes pass the active
# context's zone and pinned resolver address (see just/dns.just).
# Requires admin (NRPT cmdlets are elevation-gated). Idempotent: removes
# any existing rule for the same namespace before adding the new one.
#
# Assumes Win 11 22H2+ with WSL2 2.0+ in mirrored networking mode so the
# docker-bridge address is reachable from Windows. See docs/dev-runtime.md.

param(
    [string]$Namespace = '.projname.test',
    [string]$DnsServer = '172.30.0.53'
)

$ErrorActionPreference = 'Stop'

Get-DnsClientNrptRule -ErrorAction SilentlyContinue |
    Where-Object Namespace -eq $Namespace |
    Remove-DnsClientNrptRule -Force

Add-DnsClientNrptRule -Namespace $Namespace -NameServers $DnsServer
Write-Host "Bound $Namespace -> $DnsServer"

Read-Host -Prompt 'Done. Press Enter to close'
