[CmdletBinding(SupportsShouldProcess=$true)]
param([switch]$ShowCache)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
try {
    if ($PSCmdlet.ShouldProcess($env:COMPUTERNAME,'Flush DNS client cache')) {
        Clear-DnsClientCache -ErrorAction Stop
        Write-Information "DNS resolver cache flushed on $env:COMPUTERNAME." -InformationAction Continue
    }
    if ($ShowCache) { Get-DnsClientCache }
} catch { Write-Error "DNS cache flush failed: $($_.Exception.Message)"; throw }
