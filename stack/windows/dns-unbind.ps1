# UNTESTED: authored against documented NRPT behavior, not yet run on a
# real Windows host. Verify before relying on it.
#
# Remove the *<Namespace> NRPT rule (default: the default stack's zone; the
# just recipes pass the active context's — see just/dns.just). Requires
# admin. Safe to run when no rule exists — reports "nothing to remove"
# instead of failing.

param(
    [string]$Namespace = '.projname.test'
)

$ErrorActionPreference = 'Stop'

$rules = Get-DnsClientNrptRule -ErrorAction SilentlyContinue |
    Where-Object Namespace -eq $Namespace

if ($rules) {
    $rules | Remove-DnsClientNrptRule -Force
    Write-Host "Removed NRPT rule for $Namespace"
} else {
    Write-Host "No NRPT rule for $Namespace; nothing to remove"
}

Read-Host -Prompt 'Done. Press Enter to close'
