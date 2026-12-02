# UNTESTED: authored against documented NRPT behavior, not yet run on a
# real Windows host. Verify before relying on it.
#
# Show any NRPT rules for *<Namespace> (default: the default stack's zone; the
# just recipes pass the active context's — see just/dns.just). Read-only;
# no admin needed.

param(
    [string]$Namespace = '.projname.test'
)

$rules = Get-DnsClientNrptRule -ErrorAction SilentlyContinue |
    Where-Object Namespace -eq $Namespace

if ($rules) {
    $rules | Format-List Namespace, NameServers, Version, Comment
} else {
    Write-Host "No NRPT rule for $Namespace"
}
