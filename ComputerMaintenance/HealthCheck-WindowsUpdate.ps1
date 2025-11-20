<#
.SYNOPSIS
    Perform a health check on Windows Update.

.DESCRIPTION
    - Checks service status, last scan, pending updates.
    - Logs health report to C:\Reports.
    - Supports DryRun mode.

.PARAMETER DryRun
    Simulate health check without saving files.

.EXAMPLE
    .\HealthCheck-WindowsUpdate.ps1

.EXAMPLE
    .\HealthCheck-WindowsUpdate.ps1 -DryRun

.NOTES
    Author : HB-Admin
    Run as Administrator.
#>

[CmdletBinding()]
param(
    [switch] $DryRun
)

# Ensure output folder exists
$OutputFolder = "C:\Reports"
if (-not (Test-Path $OutputFolder)) { New-Item -Path $OutputFolder -ItemType Directory -Force | Out-Null }

$ReportFile = Join-Path $OutputFolder ("WindowsUpdate_Health_" + (Get-Date -Format "yyyyMMdd_HHmmss") + ".txt")

function Write-Log {
    param([string]$Message)
    $ts = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    $line = "$ts $Message"
    Write-Host $line
    if (-not $DryRun) { Add-Content -Path $ReportFile -Value $line }
}

Write-Log "INFO: Starting Windows Update health check on $(hostname)"

try {
    # Service check
    $wuService = Get-Service -Name wuauserv -ErrorAction Stop
    Write-Log "INFO: Windows Update service status: $($wuService.Status)"

    # Last successful scan
    try {
        $lastScan = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\Results\Install").LastSuccessTime
        Write-Log "INFO: Last successful update scan: $lastScan"
    } catch { Write-Log "WARN: Could not determine last successful scan" }

    # Pending updates
    $updateSession = New-Object -ComObject Microsoft.Update.Session
    $updateSearcher = $updateSession.CreateUpdateSearcher()
    $pending = $updateSearcher.Search("IsInstalled=0").Updates
    Write-Log "INFO: Pending updates count: $($pending.Count)"

    foreach ($update in $pending) {
        $kbid = ($update.KBArticleIDs -join ", ")
        Write-Log "Pending - $($update.Title) (KB: $kbid)"
    }

    Write-Log "INFO: Health check report saved to $ReportFile"

} catch {
    Write-Log "ERROR: Health check failed - $_"
}
